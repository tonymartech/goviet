import Foundation

var fails = 0
func check(_ keys: String, _ want: String, combining: Bool = false) {
    let got = Telex.render(keys, combining: combining)
    if !got.unicodeScalars.elementsEqual(want.unicodeScalars) {
        fails += 1
        print("FAIL \(keys) -> \(got) \(got.unicodeScalars.map { String($0.value, radix: 16) }) | muốn \(want)")
    }
}

let nfc: [(String, String)] = [
    ("tieengs", "tiếng"), ("Vieetj", "Việt"), ("nguwowif", "người"), ("nguoiwf", "người"),
    ("dduwowcj", "được"), ("dduocwj", "được"), ("Dduwowngf", "Đường"), ("NGUWOWIF", "NGƯỜI"),
    ("hoaf", "hòa"), ("thuyr", "thủy"), ("khoer", "khỏe"), ("quoocs", "quốc"), ("quys", "quý"),
    ("gif", "gì"), ("gias", "giá"), ("giuwx", "giữ"), ("giuwowngf", "giường"), ("ngoaif", "ngoài"),
    ("hoangf", "hoàng"), ("huynhf", "huỳnh"), ("tuaans", "tuấn"), ("thuowr", "thuở"), ("huow", "huơ"),
    ("muwa", "mưa"), ("luwar", "lửa"), ("ruwowuj", "rượu"), ("khuyeens", "khuyến"), ("cuoocj", "cuộc"),
    ("nhana", "nhân"), ("khongo", "không"), ("cuar", "của"), ("mias", "mía"), ("ddi", "đi"),
    ("dd", "đ"), ("ddd", "dd"), ("aaa", "aa"), ("aw", "ă"), ("aww", "aw"), ("ass", "as"), ("asz", "a"),
    ("nuawx", "nữa"), ("nuaxw", "nữa"), ("cuawr", "cửa"), ("muaw", "mưa"), ("thuaw", "thưa"),
    ("giuawx", "giữa"), ("cuuws", "cứu"), ("huuw", "hưu"), ("muaww", "muaw"), ("quawn", "quăn"),
    ("guiwr", "gửi"), ("ruouwj", "rượu"), ("nhuwngx", "những"), ("vaanx", "vẫn"), ("nghix", "nghĩ"),
    // tiếng Anh: hết là âm tiết Việt thì trả lại đúng phím đã gõ
    ("research", "research"), ("class", "class"), ("text", "text"), ("book", "book"), ("fix", "fix"),
    ("what", "what"), ("hello", "hello"), ("keyboard", "keyboard"), ("email", "email"), ("Vietnamese", "Vietnamese"),
    ("software", "software"), ("passsword", "password"), ("free", "free"), ("lesss", "less"), ("thiss", "this"), ("Google", "Google"),
    ("w", "ư"), ("ww", "w"), ("tw", "tư"), ("string", "string"), ("z", "z"), ("s", "s"),
]
for (k, w) in nfc { check(k, w.precomposedStringWithCanonicalMapping) }

check("as", "a\u{301}", combining: true)
check("aas", "\u{e2}\u{301}", combining: true)       // â dựng sẵn + sắc tổ hợp
check("nguwowif", "ng\u{1b0}\u{1a1}\u{300}i", combining: true)

func bs(_ keys: String, _ want: String) {
    let got = Telex.render(Telex.backspace(keys), combining: false)
    if got != want { fails += 1; print("FAIL backspace \(keys) -> \(got) | muốn \(want)") }
}
bs("nguwowif", "ngườ"); bs("tieengs", "tiến"); bs("Dduwowngf", "Đườn"); bs("a", ""); bs("resea", "rese"); bs("research", "researc")
// xoá lùi trong từ tiếng Anh rồi gõ tiếp vẫn là chữ thường
if Telex.render(Telex.backspace("resea") + "a", combining: false) != "resea" { fails += 1; print("FAIL gõ lại sau xoá lùi") }

func df(_ o: String, _ n: String, _ b: Int, _ i: String) {
    let d = Telex.diff(o, n)
    if d.backspaces != b || d.insert != i { fails += 1; print("FAIL diff \(o)->\(n): \(d)") }
}
df("tieng", "tiếng", 3, "ếng"); df("ngươi", "người", 2, "ời"); df("ab", "abc", 0, "c"); df("hoà", "hòa", 2, "òa"); df("a", "", 1, "")

// app Chromium xoá từng mã Unicode mỗi Backspace: gõ tổ hợp "nhatja" từng ra "nhaật", "vietje" ra "vieệt"
func chromium(_ w: String) -> String {
    var keys = "", shown = "", screen: [Unicode.Scalar] = []
    for ch in w {
        keys.append(ch); let n = Telex.render(keys, combining: true)
        let d = Telex.diff(shown, n, perScalar: true); shown = n
        screen.removeLast(d.backspaces); screen += d.insert.unicodeScalars
    }
    var s = ""; s.unicodeScalars.append(contentsOf: screen); return s
}
for (w, want) in [("nhatja", "nhật"), ("vietje", "việt"), ("tiesnge", "tiếng"), ("tiengse", "tiếng")] {
    if chromium(w) != Telex.render(w, combining: true) || chromium(w).precomposedStringWithCanonicalMapping != want {
        fails += 1; print("FAIL chromium \(w) -> \(chromium(w))")
    }
}
// bộ gõ hệ thống: client giả giữ chữ đã chốt + chữ đang gạch chân; phím bộ gõ trả lại thì app tự gõ ra
final class Screen: TextClient {
    var text = "", marked = ""
    func mark(_ s: String) { marked = s }
    func insert(_ s: String) { text += s; marked = "" }
}
func ime(_ input: [(String, UInt16)], cmd: Bool = false, on: Bool = true) -> Screen {
    let c = Composer(), scr = Screen()
    for (t, code) in input where !c.keyDown(code: code, text: t, command: cmd, control: false, option: false,
                                            vietnamese: on, combining: false, client: scr) {
        if code == 51 { if !scr.text.isEmpty { scr.text.removeLast() } } else { scr.text += t }
    }
    return scr
}
func typed(_ s: String) -> [(String, UInt16)] { s.map { $0 == "<" ? ("", 51) : (String($0), 0) } }
for (k, want) in [("nhatja vietje ", "nhật việt "), ("research ", "research "), ("tieengs.", "tiếng."),
                  ("vieet<j ", "việ "), ("ab<<<c ", "c "), ("dd ", "đ ")] {
    let s = ime(typed(k))
    if s.text != want || !s.marked.isEmpty { fails += 1; print("FAIL ime \(k) -> \(s.text)|\(s.marked)") }
}
if ime(typed("vieet")).marked != "viêt" { fails += 1; print("FAIL ime marked") }
if ime(typed("as ")).text != "á " || ime(typed("as "), on: false).text != "as " { fails += 1; print("FAIL ime V/E") }
let cmdC = Composer(), cs = Screen()
_ = cmdC.keyDown(code: 0, text: "a", command: false, control: false, option: false, vietnamese: true, combining: false, client: cs)
if cmdC.keyDown(code: 1, text: "s", command: true, control: false, option: false, vietnamese: true, combining: false, client: cs) || cs.text != "a" {
    fails += 1; print("FAIL ime ⌘ phải chốt chữ rồi trả phím tắt cho app")
}
let ch = Composer()
let seq = [(true, false, true), (false, false, false)].map { ch.flags(command: $0.0, control: $0.1, shift: $0.2, option: false, useCtrl: false) }
_ = ch.flags(command: true, control: false, shift: true, option: false, useCtrl: false)
_ = ch.keyDown(code: 0, text: "a", command: true, control: false, option: false, vietnamese: true, combining: false, client: Screen())
if seq != [false, true] || ch.flags(command: false, control: false, shift: false, option: false, useCtrl: false) {
    fails += 1; print("FAIL ime ⌘⇧ chuyển V/E")
}
print(fails == 0 ? "OK: tất cả test pass" : "\(fails) test fail")
exit(fails == 0 ? 0 : 1)
