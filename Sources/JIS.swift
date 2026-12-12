import Carbon

/// Bàn phím Nhật (JIS) gõ như bàn phím Mac kiểu Mỹ: đọc lại phím ký hiệu theo kiểu ISO,
/// giống bàn phím ảo của Karabiner (keyboard_type_v2 = iso).
enum JIS {
    static let iso: Int64 = 41
    // chỉ các phím ra khác nhau giữa JIS và ISO (hàng số + ký hiệu); mũi tên/Enter/chữ cái không đụng tới
    static let keys: Set<Int64> = [18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 33, 39, 41, 42]
    static let shiftMod = UInt32(shiftKey >> 8), optionMod = UInt32(optionKey >> 8), capsMod = UInt32(alphaLock >> 8)

    static func isJIS(_ event: CGEvent) -> Bool {
        KBGetLayoutType(Int16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeyboardType))) == OSType(kKeyboardJIS)
    }

    /// Ký tự phím `code` ra theo bố cục hiện tại với kiểu bàn phím `type`.
    static func translate(_ code: Int64, _ mods: UInt32, _ type: Int64) -> [UniChar]? {
        guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var dead: UInt32 = 0, len = 0
        var buf = [UniChar](repeating: 0, count: 4)
        let ok = data.withUnsafeBytes { raw in
            UCKeyTranslate(raw.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), UInt16(code), UInt16(kUCKeyActionDown),
                           mods, UInt32(type), OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &buf) == noErr
        }
        return ok && len > 0 ? Array(buf[0..<len]) : nil
    }

    static func toISO(_ event: CGEvent) {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        guard keys.contains(code), isJIS(event) else { return }
        let f = event.flags
        var mods: UInt32 = 0
        if f.contains(.maskShift) { mods |= shiftMod }
        if f.contains(.maskAlphaShift) { mods |= capsMod }
        guard let buf = translate(code, mods, iso) else { return }
        event.setIntegerValueField(.keyboardEventKeyboardType, value: iso)  // phím tắt (⌘[ …) cũng theo vị trí kiểu Mỹ
        // Option/Control: để macOS tự dịch (ký tự Option, dead key) theo kiểu ISO vừa gán
        if f.isDisjoint(with: [.maskAlternate, .maskControl]) { event.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: buf) }
    }

    /// Screen Sharing chỉ gửi mã phím, máy kia đọc theo kiểu JIS nên đổi chữ như `toISO` không ăn.
    /// Tìm phím JIS (+ Shift/Option) ra đúng ký tự kiểu Mỹ, vd Shift+; (":") → phím ":" riêng của JIS.
    static func forRemote(_ event: CGEvent) -> (code: Int64, shift: Bool, option: Bool)? {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let f = event.flags
        guard keys.contains(code), isJIS(event), f.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate]) else { return nil }
        let shift = f.contains(.maskShift), jis = event.getIntegerValueField(.keyboardEventKeyboardType)
        guard let want = translate(code, shift ? shiftMod : 0, iso) else { return nil }
        let mainKeys = Array(Int64(0)..<65) + [93, 94]  // bỏ bàn phím số
        for (s, o) in [(shift, false), (!shift, false), (false, true)] {  // ưu tiên giữ nguyên Shift; "\" = ⌥¥
            let mods = (s ? shiftMod : 0) | (o ? optionMod : 0)
            if let k = mainKeys.first(where: { translate($0, mods, jis) == want }) { return (k, s, o) }
        }
        return nil
    }
}
