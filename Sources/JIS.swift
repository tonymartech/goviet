import Carbon

/// Bàn phím Nhật (JIS) gõ như bàn phím Mac kiểu Mỹ: đọc lại phím ký hiệu theo kiểu ISO,
/// giống bàn phím ảo của Karabiner (keyboard_type_v2 = iso).
enum JIS {
    static let iso: Int64 = 41
    // chỉ các phím ra khác nhau giữa JIS và ISO (hàng số + ký hiệu); mũi tên/Enter/chữ cái không đụng tới
    static let keys: Set<Int64> = [18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 33, 39, 41, 42]

    static func isJIS(_ event: CGEvent) -> Bool {
        KBGetLayoutType(Int16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeyboardType))) == OSType(kKeyboardJIS)
    }

    static func toISO(_ event: CGEvent) {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        guard keys.contains(code), isJIS(event),
              let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        let f = event.flags
        var mods: UInt32 = 0
        if f.contains(.maskShift) { mods |= UInt32(shiftKey >> 8) }
        if f.contains(.maskAlphaShift) { mods |= UInt32(alphaLock >> 8) }
        var dead: UInt32 = 0, len = 0
        var buf = [UniChar](repeating: 0, count: 4)
        let ok = data.withUnsafeBytes { raw in
            UCKeyTranslate(raw.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), UInt16(code), UInt16(kUCKeyActionDown),
                           mods, UInt32(iso), OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &buf) == noErr
        }
        guard ok, len > 0 else { return }
        event.setIntegerValueField(.keyboardEventKeyboardType, value: iso)  // phím tắt (⌘[ …) cũng theo vị trí kiểu Mỹ
        // Option/Control: để macOS tự dịch (ký tự Option, dead key) theo kiểu ISO vừa gán
        if f.isDisjoint(with: [.maskAlternate, .maskControl]) { event.keyboardSetUnicodeString(stringLength: len, unicodeString: buf) }
    }
}
