import AppKit

class NoteWindowController: NSWindowController, NSWindowDelegate {

    private(set) var textView: NSTextView!
    private var scrollView: NSScrollView!

    // MARK: - Font Persistence

    private static let fontNameKey = "BNotesFontName"
    private static let fontSizeKey = "BNotesFontSize"

    /// Returns the user's persisted font, or TextEdit-matching defaults
    /// (system font at size 12 — same as Helvetica Neue 12 on most systems).
    static var preferredFont: NSFont {
        let defaults = UserDefaults.standard
        let size = CGFloat(defaults.float(forKey: fontSizeKey))
        if let name = defaults.string(forKey: fontNameKey),
           let font = NSFont(name: name, size: size > 0 ? size : 12) {
            return font
        }
        return NSFont(name: "Menlo", size: 11) ?? NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    }

    static func savePreferredFont(_ font: NSFont) {
        let defaults = UserDefaults.standard
        defaults.set(font.fontName, forKey: fontNameKey)
        defaults.set(Float(font.pointSize), forKey: fontSizeKey)
    }

    // MARK: - Initialisation

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 200, height: 120)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed          // one window per note
        window.titlebarAppearsTransparent = false
        window.center()

        self.init(window: window)
        window.delegate = self
        setupTextView()
    }

    // MARK: - Text View

    private func setupTextView() {
        guard let window = window else { return }

        scrollView = NSScrollView(frame: window.contentView!.bounds)
        scrollView.autoresizingMask = [.width, .height]
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.findBarPosition = .aboveContent

        let contentSize = scrollView.contentSize

        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)

        let textContainer = NSTextContainer(size:
            NSSize(width: contentSize.width, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        textView = NSTextView(frame: NSRect(origin: .zero, size: contentSize),
                              textContainer: textContainer)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.minSize = NSSize(width: 0, height: contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.smartInsertDeleteEnabled = false

        // Use persisted font or TextEdit-matching default
        let font = Self.preferredFont
        textView.font = font
        textView.typingAttributes = [.font: font]

        // Slight inset for comfortable reading
        textView.textContainerInset = NSSize(width: 8, height: 8)

        scrollView.documentView = textView
        window.contentView = scrollView
    }

    // MARK: - Font Panel Support

    /// Called by NSFontManager when the user picks a font in the Font Panel.
    @objc func changeFont(_ sender: Any?) {
        guard let fontManager = sender as? NSFontManager else { return }
        let newFont = fontManager.convert(Self.preferredFont)
        Self.savePreferredFont(newFont)
        applyFontToAllWindows(newFont)
    }

    private func applyFontToAllWindows(_ font: NSFont) {
        for doc in NSDocumentController.shared.documents {
            guard let wc = doc.windowControllers.first as? NoteWindowController else { continue }
            wc.textView.font = font
            wc.textView.typingAttributes = [.font: font]
        }
    }

    // MARK: - Content

    func loadContent(_ text: String) {
        textView.string = text
        // Re-apply font — setting .string replaces the text storage and
        // can discard the attributes we configured in setupTextView().
        let font = Self.preferredFont
        textView.font = font
        textView.typingAttributes = [.font: font]
    }

    // MARK: - NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        SessionManager.shared.scheduleSave()
    }

    func windowDidResize(_ notification: Notification) {
        SessionManager.shared.scheduleSave()
    }

    func windowWillClose(_ notification: Notification) {
        SessionManager.shared.scheduleSave()
    }
}
