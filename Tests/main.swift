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

print(fails == 0 ? "OK: tất cả test pass" : "\(fails) test fail")
exit(fails == 0 ? 0 : 1)
