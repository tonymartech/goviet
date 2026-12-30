import Carbon
import Cocoa
import ServiceManagement

/// App thanh menu: chặn phím bằng event tap, gõ lại chữ Việt bằng Backspace + chuỗi Unicode (giống GoTiengViet/Unikey Mac).
final class App: NSObject, NSApplicationDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let defaults = UserDefaults.standard
    let magic: Int64 = 0x6017E7  // đánh dấu phím do chính app gửi
    var tap: CFMachPort?
    var tapSource: CFRunLoopSource?
    var keys = ""    // phím Telex của từ đang gõ
    var shown = ""   // chữ của từ đó đang nằm trên màn hình
    var blocker: String?  // app đang bật Secure Input (macOS chặn mọi bộ gõ khi đó)
    var chord = false  // tổ hợp chuyển (⌘⇧ hoặc ⌃⇧) nhấn rồi nhả, không kèm phím khác
    // đang ở cửa sổ Screen Sharing: máy kia tự lo bộ gõ, phím Unicode tự tạo cũng không qua được
    var remote = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.ScreenSharing"
    var remoteDown = Set<Int64>()  // phím đã gửi cả nhấn + nhả sang máy kia, nuốt keyUp thật
    var chromium = false  // ô đang gõ thuộc app Chromium: xoá từng mã Unicode mỗi Backspace; xét lại đầu mỗi từ
    var chromiumByPid: [pid_t: Bool] = [:]

    var useCtrl: Bool {
        get { defaults.string(forKey: "hotkey") == "ctrl" }
        set { defaults.set(newValue ? "ctrl" : "cmd", forKey: "hotkey"); refresh() }
    }
    var hotkeyName: String { useCtrl ? "⌃⇧" : "⌘⇧" }
    var jisSpace: Bool {
        get { !defaults.bool(forKey: "noJISSpace") }
        set {
            defaults.set(!newValue, forKey: "noJISSpace")
            if tap != nil { stopTap(); _ = startTap() }  // tạo lại tap: khi tắt thì không nghe keyUp nữa
            JIS.useLayout(newValue)
            refresh()
        }
    }

    var vietnamese: Bool {
        get { !defaults.bool(forKey: "off") }
        set { defaults.set(!newValue, forKey: "off"); reset(); refresh() }
    }
    var combining: Bool {
        get { defaults.bool(forKey: "combining") }
        set { defaults.set(newValue, forKey: "combining"); reset(); refresh() }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        refresh()
        if jisSpace { JIS.useLayout(true) }
        IM.install()
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"), object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        // người dùng vừa thêm Gõ Việt trong Cài đặt: chọn luôn để sẵn sàng khi Secure Input
        dnc.addObserver(forName: .init("com.apple.Carbon.TISNotifyEnabledKeyboardInputSourcesChanged"), object: nil, queue: .main) { [weak self] _ in
            IM.install(retry: false); self?.refresh()
        }
        dnc.addObserver(forName: .init("com.goviet.GoViet.changed"), object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        // chờ người dùng cấp quyền Accessibility rồi tự chạy, không cần mở lại app
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            if self?.startTap() ?? true { t.invalidate() }
        }.fire()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.watchdog() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.remote = app?.bundleIdentifier == "com.apple.ScreenSharing"
            self?.reset()
        }
    }

    func watchdog() {
        if let tap, !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
        if tap != nil, !tapIsFirst() { stopTap(); reset(); if !startTap() { refresh() } }  // tạo lại hỏng thì icon báo lỗi
        if tap == nil { _ = startTap() }  // thử lại mỗi giây
        var now: String?
        if IsSecureEventInputEnabled() {
            let pid = (CGSessionCopyCurrentDictionary() as? [String: Any])?["kCGSSessionSecureInputPID"] as? Int
            now = pid.flatMap { NSRunningApplication(processIdentifier: pid_t($0))?.localizedName } ?? "Một app"
        }
        if now != blocker { blocker = now; reset(); refresh() }
    }

    func startTap() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else { return false }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown] + (jisSpace ? [.keyUp] : [])
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { proxy, type, event, ctx in
                Unmanaged<App>.fromOpaque(ctx!).takeUnretainedValue().handle(proxy, type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        refresh()
        return true
    }

    /// Screen Sharing (RFBEventHelperd) chèn tap lên đầu và gửi phím sang máy kia trước khi Gõ Việt kịp đổi phím Nhật;
    /// tap nào chặn phím đứng trước tap mình thì tạo lại để về đầu hàng.
    func tapIsFirst() -> Bool {
        var n: UInt32 = 0
        CGGetEventTapList(0, nil, &n)
        var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n))
        CGGetEventTapList(n, &list, &n)
        let first = list.prefix(Int(n)).first {
            $0.enabled && $0.options == .defaultTap && $0.tapPoint == .cgSessionEventTap && $0.eventsOfInterest & (1 << CGEventType.keyDown.rawValue) != 0
        }
        return first.map { $0.tappingProcess == getpid() } ?? true
    }

    func stopTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil; tapSource = nil
    }

    func handle(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .flagsChanged:
            // lúc Secure Input bộ gõ hệ thống tự bắt ⌘⇧/⌃⇧; tap không thấy phím thường nên cũng đếm thì đổi V/E 2 lần
            if IsSecureEventInputEnabled() && IM.isSelected() { chord = false; return pass }
            let f = event.flags.intersection([.maskControl, .maskShift, .maskCommand, .maskAlternate])
            let combo: CGEventFlags = [useCtrl ? .maskControl : .maskCommand, .maskShift]
            if f == combo { chord = true }
            else if f.isEmpty { if chord { vietnamese.toggle() }; chord = false }
            else if !f.isSubset(of: combo) { chord = false }
            return pass
        case .keyDown, .keyUp:
            // bàn phím Nhật (thay Karabiner): ký hiệu theo vị trí Mac kiểu Mỹ; 英数 (102) và かな (104) thành phím cách
            if jisSpace && remote {
                let code = event.getIntegerValueField(.keyboardEventKeycode)
                if type == .keyUp, remoteDown.remove(code) != nil { return nil }
                if type == .keyDown, let m = JIS.forRemote(event) {
                    remoteDown.insert(code)
                    sendRemote(proxy, event, m.code, shift: m.shift, option: m.option)
                    return nil
                }
            } else if jisSpace { JIS.toISO(event) }
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if jisSpace && (code == 102 || code == 104) {
                event.setIntegerValueField(.keyboardEventKeycode, value: 49)
                event.keyboardSetUnicodeString(stringLength: 1, unicodeString: [32])
                if type == .keyDown { chord = false; reset() }
                return pass
            }
            if type == .keyUp { return pass }
            if remote { chord = false; reset(); return pass }
        default: reset(); return pass  // click chuột = sang chỗ khác
        }
        chord = false
        if event.getIntegerValueField(.eventSourceUserData) == magic { return pass }
        guard vietnamese, event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty else {
            reset(); return pass
        }

        if event.getIntegerValueField(.keyboardEventKeycode) == 51 {  // Delete
            guard !keys.isEmpty else { return pass }
            keys = Telex.backspace(keys)
            return apply(proxy, pass, typed: nil)
        }
        var len = 0
        var buf = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &len, unicodeString: &buf)
        guard len == 1, let s = Unicode.Scalar(buf[0]), s.isASCII, Character(s).isLetter else {
            reset(); return pass  // space, số, dấu câu, Enter, mũi tên... kết thúc từ
        }
        if keys.isEmpty { chromium = focusedIsChromium() }
        keys.append(Character(s))
        return apply(proxy, pass, typed: String(s))
    }

    /// Đưa màn hình từ `shown` sang chữ mới; nếu phím gốc tự làm đúng việc đó thì cho nó đi qua.
    func apply(_ proxy: CGEventTapProxy, _ original: Unmanaged<CGEvent>, typed: String?) -> Unmanaged<CGEvent>? {
        let new = Telex.render(keys, combining: combining)
        let (back, insert) = Telex.diff(shown, new, perScalar: chromium)
        shown = new
        if typed == nil ? (back == 1 && insert.isEmpty) : (back == 0 && insert == typed) { return original }

        let src = CGEventSource(stateID: .privateState)
        func send(_ e: CGEvent?) {
            guard let e else { return }
            e.setIntegerValueField(.eventSourceUserData, value: magic)
            e.tapPostEvent(proxy)
        }
        for _ in 0..<back { for down in [true, false] { send(CGEvent(keyboardEventSource: src, virtualKey: 51, keyDown: down)) } }
        let u = Array(insert.utf16)
        if !u.isEmpty {
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down)
                e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
                send(e)
            }
        }
        return nil
    }

    /// Gửi phím JIS thay thế sang Screen Sharing; đổi tạm Shift/Option bằng sự kiện phím bổ trợ rồi trả lại như cũ.
    func sendRemote(_ proxy: CGEventTapProxy, _ event: CGEvent, _ code: Int64, shift: Bool, option: Bool) {
        let src = CGEventSource(stateID: .privateState)
        let kbType = JIS.ansi  // máy kia dịch theo kiểu bàn phím Mỹ, ghi đúng kiểu đó cho khớp
        func post(_ key: Int64, _ down: Bool, _ flags: CGEventFlags, modifier: Bool = false) {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(key), keyDown: down) else { return }
            if modifier { e.type = .flagsChanged }
            e.flags = flags
            e.setIntegerValueField(.keyboardEventKeyboardType, value: kbType)
            e.setIntegerValueField(.eventSourceUserData, value: magic)
            e.tapPostEvent(proxy)
        }
        // (cờ chung, cờ phím trái/phải của IOKit, cờ phím trái, mã phím trái)
        let raw = event.flags.rawValue  // đang giữ phím phải (0x4 Shift, 0x40 Option) thì nhả/bấm lại đúng phím phải, tránh kẹt Shift trái bên kia
        let mods: [(CGEventFlags, UInt64, UInt64, Int64, Bool)] = [(.maskShift, 0x6, 0x2, raw & 0x6 == 0x4 ? 60 : 56, shift),
                                                                  (.maskAlternate, 0x60, 0x20, raw & 0x60 == 0x40 ? 61 : 58, option)]
        var flags = event.flags
        var changed: [(CGEventFlags, Int64)] = []
        for (m, side, left, key, want) in mods where flags.contains(m) != want {
            flags = want ? flags.union(m).union(CGEventFlags(rawValue: left))
                         : flags.subtracting(m).subtracting(CGEventFlags(rawValue: side))
            post(key, want, flags, modifier: true)
            changed.append((m, key))
        }
        post(code, true, flags)
        post(code, false, flags)
        for (m, key) in changed.reversed() { post(key, event.flags.contains(m), event.flags, modifier: true) }
    }

    func reset() { keys = ""; shown = "" }

    /// App đang nhận phím (Spotlight, popover thanh menu không làm đổi app phía trước nên hỏi Accessibility).
    func focusedIsChromium() -> Bool {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.05)  // đang ở trong event tap, không được chờ lâu
        var v: CFTypeRef?
        var pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        if AXUIElementCopyAttributeValue(sys, kAXFocusedApplicationAttribute as CFString, &v) == .success, let v,
           CFGetTypeID(v) == AXUIElementGetTypeID() { AXUIElementGetPid(v as! AXUIElement, &pid) }
        if let known = chromiumByPid[pid] { return known }
        let yes = App.isChromium(NSRunningApplication(processIdentifier: pid))
        chromiumByPid[pid] = yes
        return yes
    }

    /// Chrome, Edge, Lark, app Electron (Claude, ChatGPT, Notion…), trình duyệt antidetect: Backspace chỉ xoá dấu tổ hợp chứ không xoá cả "ị".
    /// Nhận bằng icudtl.dat (dữ liệu ICU mà mọi bản Chromium/Electron đều mang theo), kể cả khi framework bị đổi tên.
    static func isChromium(_ app: NSRunningApplication?) -> Bool {
        guard let app else { return false }
        if let id = app.bundleIdentifier, ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser"].contains(where: id.hasPrefix) {
            return true  // cả app web cài từ trình duyệt (vỏ không mang framework)
        }
        guard let dir = app.bundleURL?.appendingPathComponent("Contents/Frameworks"),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return false }
        return names.contains { FileManager.default.fileExists(atPath: dir.appendingPathComponent("\($0)/Resources/icudtl.dat").path) }
    }

    func refresh() {
        let blocker = IM.isSelected() ? nil : self.blocker  // bộ gõ hệ thống đỡ thay lúc Secure Input
        let mark = tap == nil ? "exclamationmark.triangle.fill" : blocker == nil ? nil : "lock.fill"
        status.button?.image = Badge.image(vietnamese ? "V" : "E", filled: vietnamese && tap != nil, mark: mark)
        status.button?.title = ""
        status.button?.toolTip = tap == nil ? "Gõ Việt: chưa có quyền Accessibility"
            : blocker != nil ? "Gõ Việt: \(blocker!) đang chặn bộ gõ" : vietnamese ? "Gõ Việt: tiếng Việt" : "Gõ Việt: tiếng Anh"
        let m = NSMenu()
        if let blocker {
            let i = NSMenuItem(title: "🔒 \(blocker) đang bật Secure Input (ô mật khẩu…) nên macOS chặn bộ gõ", action: nil, keyEquivalent: "")
            i.isEnabled = false
            m.addItem(i)
            m.addItem(.separator())
        }
        m.addItem(item("Gõ tiếng Việt   (\(hotkeyName) để bật/tắt)", #selector(toggleVietnamese), vietnamese))
        m.addItem(.separator())
        m.addItem(item("Chuyển V/E bằng ⌘⇧", #selector(useCmdKey), !useCtrl))
        m.addItem(item("Chuyển V/E bằng ⌃⇧", #selector(useCtrlKey), useCtrl))
        m.addItem(.separator())
        m.addItem(switchItem("Bàn phím Nhật", "Gõ như Mac kiểu Mỹ · 英数/かな = Space", jisSpace, #selector(toggleJISSpace(_:))))
        m.addItem(.separator())
        m.addItem(item("Unicode dựng sẵn", #selector(usePrecomposed), !combining))
        m.addItem(item("Unicode tổ hợp", #selector(useCombining), combining))
        m.addItem(.separator())
        m.addItem(item("Khởi động cùng máy", #selector(toggleLogin), SMAppService.mainApp.status == .enabled))
        if tap == nil { m.addItem(item("⚠️ Cấp quyền Accessibility…", #selector(openAccessibility), false)) }
        if !IM.isEnabled() { m.addItem(item("➕ Thêm Gõ Việt vào Nguồn nhập (gõ được cả khi bị khoá mật khẩu)…", #selector(openInputSources), false)) }
        m.addItem(.separator())
        m.addItem(item("Thoát", #selector(quit), false))
        status.menu = m
    }

    func item(_ title: String, _ action: Selector, _ on: Bool) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        return i
    }

    /// Dòng menu có công tắc bật/tắt riêng (NSSwitch).
    func switchItem(_ title: String, _ detail: String, _ on: Bool, _ action: Selector) -> NSMenuItem {
        let w: CGFloat = 320, h: CGFloat = 40
        let v = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        let t = NSTextField(labelWithString: title)
        t.font = .menuFont(ofSize: 0)
        t.frame = NSRect(x: 22, y: 19, width: 200, height: 17)
        let d = NSTextField(labelWithString: detail)
        d.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        d.textColor = .secondaryLabelColor
        d.frame = NSRect(x: 22, y: 4, width: 240, height: 15)
        let sw = NSSwitch()
        sw.controlSize = .small
        sw.state = on ? .on : .off
        sw.target = self
        sw.action = action
        sw.sizeToFit()
        sw.frame.origin = NSPoint(x: w - sw.frame.width - 14, y: (h - sw.frame.height) / 2)
        sw.setAccessibilityLabel(title)
        v.autoresizingMask = [.width]      // menu rộng hơn thì view giãn theo
        sw.autoresizingMask = [.minXMargin] // công tắc luôn bám mép phải
        [t, d, sw].forEach(v.addSubview)
        let i = NSMenuItem()
        i.view = v
        return i
    }

    @objc func toggleVietnamese() { vietnamese.toggle() }
    @objc func useCmdKey() { useCtrl = false }
    @objc func useCtrlKey() { useCtrl = true }
    @objc func toggleJISSpace(_ sender: NSSwitch) { jisSpace = sender.state == .on }
    @objc func usePrecomposed() { combining = false }
    @objc func useCombining() { combining = true }
    @objc func toggleLogin() {
        let s = SMAppService.mainApp
        try? (s.status == .enabled ? s.unregister() : s.register())
        refresh()
    }
    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func openInputSources() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
    @objc func quit() { NSApp.terminate(nil) }
}

// 2 bản chạy cùng lúc sẽ cùng đảo trạng thái V/E (đọc chung UserDefaults) và cùng xử lý phím -> chỉ cho 1 bản
if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").count > 1 { exit(0) }

let delegate = App()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
