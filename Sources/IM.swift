import Carbon
import Cocoa

/// Bộ gõ hệ thống GoVietIM.app (mang theo trong Resources): chép vào ~/Library/Input Methods, đăng ký, bật, chọn.
enum IM {
    static let id = "com.goviet.inputmethod.GoViet"
    static let mode = id + ".VI"  // nguồn nhập người dùng thấy và chọn là chế độ này, không phải bản thân bộ gõ

    static func isSelected() -> Bool { JIS.sourceID(TISCopyCurrentKeyboardInputSource()?.takeRetainedValue())?.hasPrefix(id) == true }

    /// Người dùng đã thêm vào Nguồn nhập chưa. macOS không cho app tự bật bộ gõ bên thứ ba: TISEnableInputSource chỉ bật tạm
    /// trong phiên, danh sách TIS vẫn báo có, nên đọc danh sách đã lưu của macOS.
    static func isEnabled() -> Bool {
        let list = UserDefaults(suiteName: "com.apple.HIToolbox")?.array(forKey: "AppleEnabledInputSources") as? [[String: Any]] ?? []
        return list.contains { $0["Bundle ID"] as? String == id }
    }

    static func install(retry: Bool = true) {
        guard let src = Bundle.main.url(forResource: "GoVietIM", withExtension: "app") else { return }
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods")
        let dst = dir.appendingPathComponent("GoVietIM.app")
        let changed = ["Contents/MacOS/GoVietIM", "Contents/Info.plist", "Contents/Resources/menu.tiff", "Contents/Resources/en.lproj/InfoPlist.strings"].contains {
            (try? Data(contentsOf: src.appendingPathComponent($0))) != (try? Data(contentsOf: dst.appendingPathComponent($0)))
        }
        if changed {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.terminate() }  // bản cũ đang chạy thì nạp lại bản mới
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dst)
            try? FileManager.default.copyItem(at: src, to: dst)
        }
        TISRegisterInputSource(dst as CFURL)
        guard let me = JIS.source(id: mode) else {
            if retry { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { install(retry: false) } }  // macOS nạp chậm một nhịp
            return
        }
        guard isEnabled() else { return }  // chờ người dùng tự thêm (dòng ➕ trong menu)
        // chỉ thay ABC / bố cục JIS kiểu Mỹ; người đang dùng bộ gõ khác (Nhật, Trung…) thì để họ tự chọn
        let current = JIS.sourceID(TISCopyCurrentKeyboardInputSource()?.takeRetainedValue())
        if current == "com.apple.keylayout.ABC" || current == JIS.sourceID(JIS.source(name: JIS.layoutName)) { TISSelectInputSource(me) }
    }
}
