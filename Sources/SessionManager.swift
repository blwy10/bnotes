import AppKit

class SessionManager {

    static let shared = SessionManager()

    private let suiteName = "com.bnotes.app"
    private let sessionKey = "OpenSession"

    private var saveTimer: Timer?

    // MARK: - Codable State

    private struct WindowState: Codable {
        let filePath: String
        let frame: String                     // NSStringFromRect
        let scrollY: CGFloat
    }

    // MARK: - Save

    /// Debounced save — coalesces rapid window move/resize events.
    func scheduleSave() {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1.0,
                                         repeats: false) { [weak self] _ in
            self?.saveSession()
        }
    }

    func saveSession() {
        saveTimer?.invalidate()
        saveTimer = nil

        let documents = NSDocumentController.shared.documents
        var states: [WindowState] = []

        for doc in documents {
            guard let url = doc.fileURL,
                  let wc = doc.windowControllers.first,
                  let window = wc.window else { continue }

            let scrollY: CGFloat
            if let sv = window.contentView as? NSScrollView {
                scrollY = sv.contentView.bounds.origin.y
            } else {
                scrollY = 0
            }

            states.append(WindowState(
                filePath: url.path,
                frame: NSStringFromRect(window.frame),
                scrollY: scrollY
            ))
        }

        if let data = try? JSONEncoder().encode(states) {
            UserDefaults.standard.set(data, forKey: sessionKey)
        }
    }

    // MARK: - Restore

    func restoreSession(completion: @escaping () -> Void) {
        guard let data = UserDefaults.standard.data(forKey: sessionKey),
              let states = try? JSONDecoder().decode([WindowState].self, from: data),
              !states.isEmpty
        else {
            completion()
            return
        }

        let group = DispatchGroup()

        for state in states {
            let url = URL(fileURLWithPath: state.filePath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            group.enter()
            NSDocumentController.shared.openDocument(
                withContentsOf: url, display: true
            ) { doc, _, _ in
                if let window = doc?.windowControllers.first?.window {
                    let frame = NSRectFromString(state.frame)
                    if !frame.isEmpty {
                        window.setFrame(frame, display: true)
                    }
                    // Restore scroll position after layout pass
                    DispatchQueue.main.async {
                        if let sv = window.contentView as? NSScrollView {
                            sv.contentView.scroll(to: NSPoint(x: 0, y: state.scrollY))
                            sv.reflectScrolledClipView(sv.contentView)
                        }
                    }
                }
                group.leave()
            }
        }

        group.notify(queue: .main) {
            completion()
        }
    }
}
