import Cocoa
import InputMethodKit
import Carbon

/// Bộ gõ hệ thống, chỉ làm việc khi có app giữ Secure Input: lúc đó event tap của app thanh menu bị chặn hết,
/// còn InputMethodKit vẫn nhận phím. Bình thường trả hết phím cho tap (gõ ngay, không gạch chân, chạy cả Terminal).
@objc(GoVietController)
final class Controller: IMKInputController {
    let composer = Composer()
    let defaults = UserDefaults(suiteName: "com.goviet.GoViet")!  // dùng chung cài đặt với app thanh menu

    struct Client: TextClient {
        let c: IMKTextInput
        func mark(_ s: String) {
            c.setMarkedText(s, selectionRange: NSRange(location: s.utf16.count, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        func insert(_ s: String) { c.insertText(s, replacementRange: NSRange(location: NSNotFound, length: 0)) }
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged]).rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let c = sender as? IMKTextInput else { return false }
        // Screen Sharing: máy kia tự lo bộ gõ. shortcut: chỉ nhận Screen Sharing của Apple, app điều khiển từ xa khác thì thêm vào đây
        if c.bundleIdentifier() == "com.apple.ScreenSharing" { return false }
        let combining = defaults.bool(forKey: "combining")
        guard IsSecureEventInputEnabled() else { composer.commit(combining, Client(c: c)); return false }
        // app giữ Secure Input thường là app đang có ô mật khẩu: không đụng vào, kẻo đổi mật khẩu thành chữ có dấu.
        // shortcut: app đó kẹt Secure Input mà vẫn muốn gõ tiếng Việt ở ô khác của nó thì chưa được, muốn thế phải nhận ra ô mật khẩu qua Accessibility
        // không biết app nào giữ thì cũng không đụng (an toàn hơn đoán)
        let pid = (CGSessionCopyCurrentDictionary() as? [String: Any])?["kCGSSessionSecureInputPID"] as? Int
        if pid == nil || NSRunningApplication(processIdentifier: pid_t(pid!))?.bundleIdentifier == c.bundleIdentifier() {
            composer.commit(combining, Client(c: c)); return false
        }
        let f = event.modifierFlags
        if event.type == .flagsChanged {
            if composer.flags(command: f.contains(.command), control: f.contains(.control), shift: f.contains(.shift),
                              option: f.contains(.option), useCtrl: defaults.string(forKey: "hotkey") == "ctrl") {
                composer.commit(combining, Client(c: c))
                defaults.set(!defaults.bool(forKey: "off"), forKey: "off")
                DistributedNotificationCenter.default().postNotificationName(.init("com.goviet.GoViet.changed"), object: nil, deliverImmediately: true)
            }
            return false
        }
        guard event.type == .keyDown else { return false }
        return composer.keyDown(code: event.keyCode, text: event.characters, command: f.contains(.command), control: f.contains(.control),
                                option: f.contains(.option), vietnamese: !defaults.bool(forKey: "off"), combining: combining, client: Client(c: c))
    }

    // click chuột, đổi ô, đổi app, đổi nguồn nhập: chốt chữ đang gõ
    override func commitComposition(_ sender: Any!) {
        if let c = sender as? IMKTextInput { composer.commit(defaults.bool(forKey: "combining"), Client(c: c)) }
    }
    override func deactivateServer(_ sender: Any!) {
        commitComposition(sender)
        super.deactivateServer(sender)
    }
    // bàn phím Nhật: lúc Secure Input tap không đổi phím được, nên bám bố cục "ABC (JIS kiểu Mỹ)" nếu máy đang bật nó
    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        let jis = "org.unknown.keylayout.ABCJISkiểuMỹ"
        if (TISCreateInputSourceList([kTISPropertyInputSourceID: jis] as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource])?.isEmpty == false {
            (sender as? IMKTextInput)?.overrideKeyboard(withKeyboardNamed: jis)
        }
    }
}

let server = IMKServer(name: "com.goviet.inputmethod.GoViet_Connection", bundleIdentifier: Bundle.main.bundleIdentifier)
_ = server
NSApplication.shared.run()
