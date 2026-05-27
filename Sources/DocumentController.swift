import AppKit

class DocumentController: NSDocumentController {

    /// Flag set during app termination so NoteDocument.canClose skips its
    /// custom dialog and lets the framework close everything silently.
    var isTerminating = false

    // MARK: - Managed Notes Directory

    static let managedNotesDirectory: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Notes")
    }()

    static func ensureManagedDirectoryExists() {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        let path = managedNotesDirectory.path
        if !fm.fileExists(atPath: path, isDirectory: &isDir) {
            try? fm.createDirectory(at: managedNotesDirectory,
                                    withIntermediateDirectories: true)
        }
    }

    // MARK: - Autosave

    /// Check for dirty documents every 2 seconds.
    override var autosavingDelay: TimeInterval {
        get { 2.0 }
        set { /* fixed at 2 s */ }
    }

    // MARK: - New Document

    /// Core routine: creates a new .txt in ~/Notes/ and opens it as a document.
    private func createManagedNote(display: Bool) throws -> NSDocument {
        Self.ensureManagedDirectoryExists()
        let filename = generateUniqueFilename()
        let fileURL = Self.managedNotesDirectory.appendingPathComponent(filename)
        FileManager.default.createFile(atPath: fileURL.path, contents: Data())

        let doc = try makeDocument(withContentsOf: fileURL,
                                   ofType: "public.plain-text")
        addDocument(doc)
        doc.makeWindowControllers()
        if display { doc.showWindows() }
        return doc
    }

    /// Called by the framework on launch (when no other document is opened)
    /// and by our own code when creating a blank note.
    override func openUntitledDocumentAndDisplay(_ displayDocument: Bool) throws -> NSDocument {
        return try createManagedNote(display: displayDocument)
    }

    /// Cmd+N menu action.
    override func newDocument(_ sender: Any?) {
        do {
            _ = try createManagedNote(display: true)
        } catch {
            NSApp.presentError(error)
        }
    }

    // MARK: - Document Tracking (session persistence)

    override func addDocument(_ document: NSDocument) {
        super.addDocument(document)
        SessionManager.shared.scheduleSave()
    }

    override func removeDocument(_ document: NSDocument) {
        super.removeDocument(document)
        if !isTerminating {
            SessionManager.shared.scheduleSave()
        }
    }

    // MARK: - Helpers

    func isManagedNote(_ document: NSDocument) -> Bool {
        guard let fileURL = document.fileURL else { return true }
        return fileURL.standardizedFileURL.path
            .hasPrefix(Self.managedNotesDirectory.standardizedFileURL.path)
    }

    private func generateUniqueFilename() -> String {
        let base = Self.managedNotesDirectory
        let fm = FileManager.default

        // Try "Untitled.txt", then "Untitled 2.txt", "Untitled 3.txt", …
        let first = "Untitled.txt"
        if !fm.fileExists(atPath: base.appendingPathComponent(first).path) {
            return first
        }

        var n = 2
        while true {
            let name = "Untitled \(n).txt"
            if !fm.fileExists(atPath: base.appendingPathComponent(name).path) {
                return name
            }
            n += 1
        }
    }
}
