import Cocoa

/// Icon thanh menu dạng nhãn bo góc (template: macOS tự tô theo nền sáng/tối).
/// V = nhãn đặc, chữ khoét rỗng; E = nhãn viền; mark = biểu tượng SF nhỏ bên phải (khoá khi Secure Input, cảnh báo khi thiếu quyền).
enum Badge {
    static func image(_ letter: String, filled: Bool, mark: String? = nil) -> NSImage {
        let box = NSRect(x: 0.5, y: 2, width: 19, height: 14)
        let width: CGFloat = mark == nil ? 20 : 31
        let img = NSImage(size: NSSize(width: width, height: 18), flipped: false) { _ in
            let base = NSFont.systemFont(ofSize: 11.5, weight: .heavy)
            let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 11.5) } ?? base
            let text = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: NSColor.black])
            // căn giữa theo chiều cao chữ hoa, không theo cả khung dòng
            let origin = NSPoint(x: box.midX - text.size().width / 2, y: box.midY - font.capHeight / 2 + font.descender)
            if filled {
                NSColor.black.setFill()
                NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                text.draw(at: origin)
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            } else {
                let ring = NSBezierPath(roundedRect: box.insetBy(dx: 0.75, dy: 0.75), xRadius: 3.5, yRadius: 3.5)
                ring.lineWidth = 1.5
                NSColor.black.setStroke()
                ring.stroke()
                text.draw(at: origin)
            }
            if let mark, let sym = NSImage(systemSymbolName: mark, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .bold)) {
                let s = sym.size
                sym.draw(in: NSRect(x: 22 + (9 - s.width) / 2, y: box.midY - s.height / 2, width: s.width, height: s.height))
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
