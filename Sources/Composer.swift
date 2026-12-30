/// Chỗ hiển thị chữ của bộ gõ hệ thống: chữ đang gõ (gạch chân) và chữ đã chốt.
protocol TextClient {
    func mark(_ s: String)
    func insert(_ s: String)
}

/// Gõ Telex bằng marked text: từ đang gõ hiện gạch chân, hết từ thì chốt. Không có Backspace giả.
final class Composer {
    var keys = ""     // phím Telex của từ đang gõ
    var chord = false // tổ hợp chuyển V/E nhấn rồi nhả, không kèm phím khác

    /// true = bộ gõ đã xử lý phím (app không nhận nữa).
    func keyDown(code: UInt16, text: String?, command: Bool, control: Bool, option: Bool,
                 vietnamese: Bool, combining: Bool, client: TextClient) -> Bool {
        chord = false
        if command || control || option || !vietnamese { commit(combining, client); return false }
        if code == 51 {  // Delete
            guard !keys.isEmpty else { return false }
            keys = Telex.backspace(keys)
            client.mark(Telex.render(keys, combining: combining))
            return true
        }
        if let text, text.unicodeScalars.count == 1, let s = text.unicodeScalars.first, s.isASCII, Character(s).isLetter {
            keys.append(Character(s))
            client.mark(Telex.render(keys, combining: combining))
            return true
        }
        commit(combining, client)  // cách, số, dấu câu, Enter, mũi tên… kết thúc từ rồi để app nhận phím đó
        return false
    }

    func commit(_ combining: Bool, _ client: TextClient) {
        guard !keys.isEmpty else { return }
        client.insert(Telex.render(keys, combining: combining))
        keys = ""
    }

    /// Phím bổ trợ đổi: true khi vừa nhả hết tổ hợp chuyển V/E (⌘⇧ hoặc ⌃⇧) mà không bấm phím nào khác.
    func flags(command: Bool, control: Bool, shift: Bool, option: Bool, useCtrl: Bool) -> Bool {
        let held = [command, control, shift, option]
        let combo = [!useCtrl, useCtrl, true, false]
        if held == combo { chord = true; return false }
        if !held.contains(true) { defer { chord = false }; return chord }
        if zip(held, combo).contains(where: { $0 && !$1 }) { chord = false }
        return false
    }
}
