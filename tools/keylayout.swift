// Sinh Resources/GoViet JIS.keylayout: bố cục ABC đọc theo kiểu ISO cho mọi bàn phím, 英数/かな = dấu cách.
// Giống Karabiner (keyboard_type_v2 = iso) nhưng là bố cục của macOS nên chạy cả trong ô mật khẩu (Secure Input).
// Chạy: swift tools/keylayout.swift > "Resources/GoViet JIS.keylayout"
import Carbon

let abc = (TISCreateInputSourceList([kTISPropertyInputSourceID: "com.apple.keylayout.ABC"] as CFDictionary, true)
    .takeRetainedValue() as! [TISInputSource])[0]
let data = Unmanaged<CFData>.fromOpaque(TISGetInputSourceProperty(abc, kTISPropertyUnicodeKeyLayoutData)!).takeUnretainedValue() as Data

func out(_ code: Int, _ mods: Int, _ type: UInt32) -> [UniChar] {
    var dead: UInt32 = 0, len = 0
    var buf = [UniChar](repeating: 0, count: 4)
    // shortcut: bỏ dead key của Option (⌥e, ⌥u…) — ra luôn dấu đứng riêng; cần thì thêm <actions>
    _ = data.withUnsafeBytes { UCKeyTranslate($0.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), UInt16(code),
        UInt16(kUCKeyActionDown), UInt32(mods), type, OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &buf) }
    return Array(buf[0..<len])
}
func xml(_ u: [UniChar]) -> String {
    u.map { c in
        let s = String(utf16CodeUnits: [c], count: 1)
        return c > 0x20 && c < 0x7F && !"&<>\"'".contains(s) ? s : String(format: "&#x%04X;", c)
    }.joined()
}

// (chỉ số keyMap, modifier của UCKeyTranslate: cmd=1 shift=2 caps=4 option=8 control=16, khai báo trong modifierMap)
let maps: [(Int, String)] = [(0, ""), (2, "anyShift caps?"), (4, "caps"), (8, "anyOption"), (10, "anyShift caps? anyOption"),
                             (12, "caps anyOption"), (1, "anyShift? caps? anyOption? command"), (16, "anyShift? caps? anyOption? command? anyControl")]
let space: Set<Int> = [102, 104]       // 英数, かな
let keepJIS: Set<Int> = [93, 94, 95]   // ¥, _, phím , bàn số: kiểu ISO không có, giữ như JIS

var s = """
<?xml version="1.1" encoding="UTF-8"?>
<!DOCTYPE keyboard SYSTEM "file://localhost/System/Library/DTDs/KeyboardLayout.dtd">
<keyboard group="0" id="15601" name="ABC (JIS kiểu Mỹ)" maxout="1">
    <layouts>
        <layout first="0" last="255" mapSet="map" modifiers="mods"/>
    </layouts>
    <modifierMap id="mods" defaultIndex="0">

"""
for (i, m) in maps.enumerated() { s += "        <keyMapSelect mapIndex=\"\(i)\"><modifier keys=\"\(m.1)\"/></keyMapSelect>\n" }
s += "    </modifierMap>\n    <keyMapSet id=\"map\">\n"
for (i, m) in maps.enumerated() {
    s += "        <keyMap index=\"\(i)\">\n"
    for code in 0..<128 {
        let u = space.contains(code) ? [UniChar(32)] : out(code, m.0, keepJIS.contains(code) ? 42 : 41)  // 42 = JIS
        if !u.isEmpty { s += "            <key code=\"\(code)\" output=\"\(xml(u))\"/>\n" }
    }
    s += "        </keyMap>\n"
}
s += "    </keyMapSet>\n</keyboard>\n"
print(s, terminator: "")
