import Foundation

/// Telex engine: phím gõ thô của 1 từ -> chữ tiếng Việt. Mỗi lần gõ đều dựng lại từ đầu nên undo (aaa, ass, ww...) tự nhiên.
enum Telex {
    static let vowels = "aăâeêioôơuưy"
    static let toneOf: [Character: Int] = ["z": 0, "s": 1, "f": 2, "r": 3, "x": 4, "j": 5]
    static let toneKey: [Character] = ["z", "s", "f", "r", "x", "j"]
    // sắc, huyền, hỏi, ngã, nặng
    static let marks: [Unicode.Scalar] = ["\u{0}", "\u{301}", "\u{300}", "\u{309}", "\u{303}", "\u{323}"]
    static let encodeMap: [Character: String] = ["ă": "aw", "â": "aa", "ê": "ee", "ô": "oo", "ơ": "ow", "ư": "uw", "đ": "dd"]

    static func low(_ c: Character) -> Character { Character(c.lowercased()) }
    static func cased(_ c: Character, like ref: Character) -> Character { ref.isUppercase ? Character(c.uppercased()) : c }
    static func base(_ c: Character) -> Character {
        switch low(c) { case "ă", "â": return "a"; case "ê": return "e"; case "ô", "ơ": return "o"; default: return low(c) }
    }

    /// Cụm nguyên âm cuối cùng; u của "qu" và i của "gi" thuộc phụ âm đầu.
    static func cluster(_ L: [Character]) -> Range<Int>? {
        let l = L.map(low)
        var end = l.count
        while end > 0 && !vowels.contains(l[end - 1]) { end -= 1 }
        guard end > 0 else { return nil }
        var start = end - 1
        while start > 0 && vowels.contains(l[start - 1]) { start -= 1 }
        if end - start > 1 && start > 0 && ((l[start - 1] == "q" && l[start] == "u") || (l[start - 1] == "g" && l[start] == "i")) {
            start += 1
        }
        return start..<end
    }

    /// Vị trí đặt dấu thanh (kiểu cũ: hòa, thủy).
    static func tonePos(_ L: [Character]) -> Int? {
        guard let r = cluster(L) else { return nil }
        let l = L.map(low)
        if let i = r.last(where: { "ăâêôơư".contains(l[$0]) }) { return i }
        if r.count == 1 { return r.lowerBound }
        if r.upperBound < L.count { return r.upperBound - 1 }  // có phụ âm cuối: hoàng, huỳnh
        return r.count == 3 ? r.lowerBound + 1 : r.lowerBound  // ngoài / mía, của
    }

    // Kiểm tra âm tiết tiếng Việt (để nhận ra từ tiếng Anh). So trên bộ khung: bỏ mũ/móc, đ -> d.
    static let initials: Set<String> = ["", "b", "c", "ch", "d", "g", "gh", "h", "k", "kh", "l", "m", "n", "ng", "ngh",
                                        "nh", "p", "ph", "q", "r", "s", "t", "th", "tr", "v", "x"]
    static let finals: Set<String> = ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"]
    static let rhymes = "a ai ao au ay e eo eu i ia iu ie ieu o oa oai oay oe oeo oi oo u ua uay ue ui uo uoi uou uu uy uya uyu uye y ye yeu"
        .split(separator: " ").map(String.init)
    static let rhymePrefixes = Set(rhymes.flatMap { r in (1...r.count).map { String(r.prefix($0)) } })
    static let openRhymes: Set<String> = ["ai", "ao", "au", "ay", "eo", "eu", "ia", "iu", "oi", "ui", "uu", "ieu", "oai", "oay",
                                          "oeo", "uay", "uoi", "uou", "uya", "uyu", "yeu"]  // không đi với phụ âm cuối

    /// Chữ đang gõ có thể là (phần đầu của) 1 âm tiết tiếng Việt không.
    static func plausible(_ L: [Character], tone: Int) -> Bool {
        let c = L.map { ch -> Character in
            switch low(ch) { case "ă", "â": return "a"; case "ê": return "e"; case "ô", "ơ": return "o"; case "ư": return "u"; case "đ": return "d"; default: return low(ch) }
        }
        let isV = { (x: Character) in "aeiouy".contains(x) }
        let i = c.firstIndex(where: isV) ?? c.count
        let j = c[i...].firstIndex(where: { !isV($0) }) ?? c.count
        var initial = String(c[..<i]), v = String(c[i..<j])
        let f = String(c[j...])
        if initial == "q" {
            guard v.isEmpty || v.first == "u" else { return false }
            if !v.isEmpty { initial = "qu"; v.removeFirst() }
        } else if initial == "g" && v.count > 1 && v.first == "i" {
            initial = "gi"; v.removeFirst()
        }
        guard initial == "qu" || initial == "gi" || initials.contains(initial) else { return false }
        if v.isEmpty { return f.isEmpty }
        guard rhymePrefixes.contains(v), finals.contains(f) else { return false }
        if !f.isEmpty && openRhymes.contains(v) { return false }
        if ["c", "ch", "p", "t"].contains(f) && ![0, 1, 5].contains(tone) { return false }  // tắt, tạt: chỉ sắc/nặng
        return true
    }

    /// ưo -> ươ; uơ + chữ sau -> ươ (giữ "thuở", "huơ", "quơ")
    static func normalize(_ L: [Character]) -> [Character] {
        var L = L
        let l = L.map(low)
        for i in 0..<max(0, L.count - 1) {
            if l[i] == "ư" && l[i + 1] == "o" { L[i + 1] = cased("ơ", like: L[i + 1]) }
            if l[i] == "u" && l[i + 1] == "ơ" && i + 2 < L.count && (i == 0 || l[i - 1] != "q") { L[i] = cased("ư", like: L[i]) }
        }
        return L
    }

    /// Đầu chuỗi phím có ký tự này = từ đã thành chữ thường (sau khi xoá lùi trong từ tiếng Anh).
    static let literalMark: Character = "\u{1}"

    /// literal = từ đã thôi biến đổi: không phải tiếng Việt (trả lại phím gốc) hoặc người gõ đã gõ lặp để huỷ.
    static func compose(_ keys: String) -> (letters: [Character], tone: Int, literal: Bool) {
        if keys.first == literalMark { return (Array(keys.dropFirst()), 0, true) }
        var L: [Character] = [], tone = 0, lonelyW = false, frozen = false, typed = ""
        for k in keys {
            typed.append(k)
            if frozen { L.append(k); continue }
            defer {
                if !frozen && !plausible(normalize(L), tone: tone) { L = Array(typed); tone = 0; frozen = true }
            }
            let lk = low(k)
            let wasLonelyW = lonelyW
            lonelyW = false

            if let t = toneOf[lk], cluster(L) != nil {
                if t != tone { tone = t; continue }
                tone = 0; frozen = true  // gõ lại cùng phím dấu = bỏ dấu, in ra chữ thường, từ này thôi gõ dấu
            }

            switch lk {
            case "d":
                if let f = L.first, low(f) == "d" { L[0] = cased("đ", like: f); continue }
                if let f = L.first, low(f) == "đ" { L[0] = cased("d", like: f); L.append(k); frozen = true; continue }
            case "a", "e", "o":
                let hat: Character = lk == "a" ? "â" : lk == "e" ? "ê" : "ô"
                if let r = cluster(L), let i = r.last(where: { base(L[$0]) == lk }) {
                    if low(L[i]) == hat { L[i] = cased(lk, like: L[i]); L.append(k); frozen = true } else { L[i] = cased(hat, like: L[i]) }
                    continue
                }
            case "w":
                if wasLonelyW, let last = L.last, low(last) == "ư" { L[L.count - 1] = k; frozen = true; continue }  // ww -> w
                if let r = cluster(L) {
                    let l = L.map(low)
                    // uo + w -> uơ (thành ươ khi gõ tiếp chữ sau, xem normalize)
                    if let i = r.first(where: { $0 + 1 < r.upperBound && "uư".contains(l[$0]) && "oơ".contains(l[$0 + 1]) }) {
                        if l[i + 1] == "ơ" {
                            L[i] = cased("u", like: L[i]); L[i + 1] = cased("o", like: L[i + 1]); L.append(k); frozen = true
                        } else {
                            L[i + 1] = cased("ơ", like: L[i + 1])
                        }
                        continue
                    }
                    // ua/uu + w -> ưa/ưu (mưa, cứu); u của "qu" đã bị loại khỏi cụm nên "quaw" vẫn ra "quă"
                    let s = r.lowerBound
                    let uFirst = r.count >= 2 && "uư".contains(l[s]) && "au".contains(l[s + 1]) ? s : nil
                    if let i = uFirst ?? r.last(where: { "aăâoôơuư".contains(l[$0]) }) {
                        switch l[i] {
                        case "ă": L[i] = cased("a", like: L[i]); L.append(k); frozen = true
                        case "ơ": L[i] = cased("o", like: L[i]); L.append(k); frozen = true
                        case "ư": L[i] = cased("u", like: L[i]); L.append(k); frozen = true
                        case "a", "â": L[i] = cased("ă", like: L[i])
                        case "o", "ô": L[i] = cased("ơ", like: L[i])
                        default: L[i] = cased("ư", like: L[i])
                        }
                        continue
                    }
                }
                L.append(cased("ư", like: k)); lonelyW = true; continue
            default: break
            }
            L.append(k)
        }
        return (frozen ? L : normalize(L), tone, frozen)
    }

    /// combining = Unicode tổ hợp kiểu Unikey: chữ có mũ/móc dựng sẵn + dấu thanh tổ hợp.
    static func render(_ keys: String, combining: Bool) -> String {
        let (L, tone, _) = compose(keys)
        let pos = tone == 0 ? nil : tonePos(L)
        var s = ""
        for (i, c) in L.enumerated() {
            s += String(c).precomposedStringWithCanonicalMapping
            if i == pos { s.unicodeScalars.append(marks[tone]) }
        }
        return combining ? s : s.precomposedStringWithCanonicalMapping
    }

    /// Từ chữ cũ trên màn hình -> chữ mới: số lần Backspace cần gửi + phần chữ cần gõ thêm.
    /// perScalar: app xoá từng mã Unicode mỗi Backspace (Chromium/Electron), app macOS gốc xoá cả chữ có dấu tổ hợp.
    static func diff(_ old: String, _ new: String, perScalar: Bool = false) -> (backspaces: Int, insert: String) {
        let o = Array(old), n = Array(new)
        var p = 0
        while p < o.count && p < n.count && o[p] == n[p] { p += 1 }
        return (perScalar ? String(o[p...]).unicodeScalars.count : o.count - p, String(n[p...]))
    }

    /// Xoá 1 chữ đang hiển thị rồi mã hoá ngược thành phím Telex; từ đã thành chữ thường thì giữ nguyên là chữ thường.
    /// shortcut: từ "xoong" mã hoá ngược sẽ ghép lại thành "xông"; từ tiếng Việt chuẩn thì đúng.
    static func backspace(_ keys: String) -> String {
        var (L, tone, literal) = compose(keys)
        guard !L.isEmpty else { return "" }
        L.removeLast()
        if L.isEmpty { return "" }
        if literal { return String(literalMark) + String(L) }
        var s = ""
        for c in L {
            let t = encodeMap[low(c)] ?? String(low(c))
            s += c.isUppercase ? t.prefix(1).uppercased() + t.dropFirst() : t
        }
        if tone != 0 && cluster(L) != nil { s.append(toneKey[tone]) }
        return s
    }
}
