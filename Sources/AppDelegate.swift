import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {

    lazy var searchPanelController = SearchPanelController()

    // MARK: - App Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DocumentController.ensureManagedDirectoryExists()
        SessionManager.shared.restoreSession {
            // If nothing was restored, open a blank note
            if NSDocumentController.shared.documents.isEmpty {
                NSDocumentController.shared.newDocument(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Save session while documents are still open, then prevent
        // further saves during the teardown sequence.
        SessionManager.shared.saveSession()
        UserDefaults.standard.synchronize()
        (NSDocumentController.shared as? DocumentController)?.isTerminating = true
        // autosavesInPlace ensures dirty documents are saved before quit
        return .terminateNow
    }

    /// Prevent the framework from opening an untitled document automatically
    /// on launch — we manage this ourselves via session restore.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSDocumentController.shared.newDocument(nil)
        }
        return true
    }

    // MARK: - Dock Menu

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "New Document",
                     action: #selector(NSDocumentController.newDocument(_:)),
                     keyEquivalent: "")
        return menu
    }

    // MARK: - Actions

    @objc func showSearchPanel(_ sender: Any?) {
        searchPanelController.showPanel()
    }

    // MARK: - Menu Bar

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        mainMenu.addItem(buildAppMenu())
        mainMenu.addItem(buildFileMenu())
        mainMenu.addItem(buildEditMenu())
        mainMenu.addItem(buildFormatMenu())
        mainMenu.addItem(buildWindowMenu())
        mainMenu.addItem(buildHelpMenu())

        NSApp.mainMenu = mainMenu
    }

    // -- App menu ----------------------------------------------------------

    private func buildAppMenu() -> NSMenuItem {
        let menu = NSMenu()
        menu.addItem(withTitle: "About bnotes",
                     action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())

        let services = NSMenu(title: "Services")
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        servicesItem.submenu = services
        NSApp.servicesMenu = services
        menu.addItem(servicesItem)
        menu.addItem(.separator())

        menu.addItem(withTitle: "Hide bnotes",
                     action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = menu.addItem(withTitle: "Hide Others",
                                      action: #selector(NSApplication.hideOtherApplications(_:)),
                                      keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(withTitle: "Show All",
                     action: #selector(NSApplication.unhideAllApplications(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit bnotes",
                     action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let item = NSMenuItem()
        item.submenu = menu
        return item
    }

    // -- File menu ---------------------------------------------------------

    private func buildFileMenu() -> NSMenuItem {
        let menu = NSMenu(title: "File")

        menu.addItem(withTitle: "New",
                     action: #selector(NSDocumentController.newDocument(_:)),
                     keyEquivalent: "n")
        menu.addItem(withTitle: "Open\u{2026}",
                     action: #selector(NSDocumentController.openDocument(_:)),
                     keyEquivalent: "o")

        menu.addItem(.separator())
        menu.addItem(withTitle: "Close",
                     action: #selector(NSWindow.performClose(_:)),
                     keyEquivalent: "w")
        menu.addItem(withTitle: "Save",
                     action: #selector(NSDocument.save(_:)),
                     keyEquivalent: "s")

        let saveAs = NSMenuItem(title: "Save As\u{2026}",
                                action: #selector(NSDocument.saveAs(_:)),
                                keyEquivalent: "s")
        saveAs.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(saveAs)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Revert to Saved",
                     action: #selector(NSDocument.revertToSaved(_:)),
                     keyEquivalent: "")

        let item = NSMenuItem()
        item.submenu = menu
        return item
    }

    // -- Edit menu ---------------------------------------------------------

    private func buildEditMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Edit")

        menu.addItem(withTitle: "Undo",
                     action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Redo",
                              action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(redo)
        menu.addItem(.separator())

        menu.addItem(withTitle: "Cut",
                     action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy",
                     action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste",
                     action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Select All",
                     action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(.separator())

        // Find submenu
        let findSub = NSMenu(title: "Find")

        let find = NSMenuItem(title: "Find\u{2026}",
                              action: #selector(NSTextView.performFindPanelAction(_:)),
                              keyEquivalent: "f")
        find.tag = Int(NSTextFinder.Action.showFindInterface.rawValue)
        findSub.addItem(find)

        let findNext = NSMenuItem(title: "Find Next",
                                  action: #selector(NSTextView.performFindPanelAction(_:)),
                                  keyEquivalent: "g")
        findNext.tag = Int(NSTextFinder.Action.nextMatch.rawValue)
        findSub.addItem(findNext)

        let findPrev = NSMenuItem(title: "Find Previous",
                                  action: #selector(NSTextView.performFindPanelAction(_:)),
                                  keyEquivalent: "g")
        findPrev.keyEquivalentModifierMask = [.command, .shift]
        findPrev.tag = Int(NSTextFinder.Action.previousMatch.rawValue)
        findSub.addItem(findPrev)

        findSub.addItem(.separator())

        let searchNotes = NSMenuItem(title: "Find Across Notes\u{2026}",
                                     action: #selector(AppDelegate.showSearchPanel(_:)),
                                     keyEquivalent: "f")
        searchNotes.keyEquivalentModifierMask = [.command, .shift]
        findSub.addItem(searchNotes)

        let findMenuItem = NSMenuItem(title: "Find", action: nil, keyEquivalent: "")
        findMenuItem.submenu = findSub
        menu.addItem(findMenuItem)

        // Spelling & Grammar
        menu.addItem(.separator())
        let spelling = NSMenuItem(title: "Spelling and Grammar", action: nil, keyEquivalent: "")
        let spellingMenu = NSMenu(title: "Spelling and Grammar")
        spellingMenu.addItem(withTitle: "Show Spelling and Grammar",
                             action: #selector(NSText.showGuessPanel(_:)),
                             keyEquivalent: ":")
        spellingMenu.addItem(withTitle: "Check Spelling",
                             action: #selector(NSText.checkSpelling(_:)),
                             keyEquivalent: ";")
        spelling.submenu = spellingMenu
        menu.addItem(spelling)

        let item = NSMenuItem()
        item.submenu = menu
        return item
    }

    // -- Format menu -------------------------------------------------------

    private func buildFormatMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Format")

        // Font submenu (standard macOS pattern)
        let fontSub = NSMenu(title: "Font")

        fontSub.addItem(withTitle: "Show Fonts",
                        action: #selector(NSFontManager.orderFrontFontPanel(_:)),
                        keyEquivalent: "t")
        fontSub.addItem(.separator())
        fontSub.addItem(withTitle: "Bigger",
                        action: #selector(NSFontManager.modifyFont(_:)),
                        keyEquivalent: "+")
        fontSub.items.last?.tag = 3   // NSFontAction.sizeUpAction
        fontSub.addItem(withTitle: "Smaller",
                        action: #selector(NSFontManager.modifyFont(_:)),
                        keyEquivalent: "-")
        fontSub.items.last?.tag = 4   // NSFontAction.sizeDownAction

        let fontMenuItem = NSMenuItem(title: "Font", action: nil, keyEquivalent: "")
        fontMenuItem.submenu = fontSub
        menu.addItem(fontMenuItem)

        let item = NSMenuItem()
        item.submenu = menu
        return item
    }

    // -- Window menu -------------------------------------------------------

    private func buildWindowMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Window")

        menu.addItem(withTitle: "Minimize",
                     action: #selector(NSWindow.performMiniaturize(_:)),
                     keyEquivalent: "m")
        menu.addItem(withTitle: "Zoom",
                     action: #selector(NSWindow.performZoom(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Bring All to Front",
                     action: #selector(NSApplication.arrangeInFront(_:)),
                     keyEquivalent: "")

        let item = NSMenuItem()
        item.submenu = menu
        NSApp.windowsMenu = menu
        return item
    }

    // -- Help menu ---------------------------------------------------------

    private func buildHelpMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Help")
        let item = NSMenuItem()
        item.submenu = menu
        NSApp.helpMenu = menu
        return item
    }
}
