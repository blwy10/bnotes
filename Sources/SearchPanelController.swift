import AppKit

class SearchPanelController: NSWindowController, NSSearchFieldDelegate,
                              NSTableViewDataSource, NSTableViewDelegate {

    enum SearchScope: Int { case openWindows = 0, allNotes = 1 }

    struct SearchResult {
        let filePath: String
        let fileName: String
        let lineNumber: Int
        let lineContent: String
        let document: NoteDocument?      // nil if not currently open
    }

    private var searchField: NSSearchField!
    private var scopeControl: NSSegmentedControl!
    private var tableView: NSTableView!
    private var statusLabel: NSTextField!

    private var results: [SearchResult] = []
    private var searchWorkItem: DispatchWorkItem?

    // MARK: - Init

    convenience init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable, .resizable, .utilityWindow,
                        .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Find Across Notes"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 320, height: 200)
        panel.center()

        self.init(window: panel)
        buildUI()
    }

    // MARK: - Public

    func showPanel() {
        window?.makeKeyAndOrderFront(nil)
        searchField.becomeFirstResponder()
    }

    // MARK: - UI

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        // Search field
        searchField = NSSearchField()
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = "Search notes\u{2026}"
        searchField.delegate = self
        searchField.sendsWholeSearchString = false
        searchField.sendsSearchStringImmediately = true
        contentView.addSubview(searchField)

        // Scope toggle
        scopeControl = NSSegmentedControl(labels: ["Open Windows", "All Notes"],
                                          trackingMode: .selectOne,
                                          target: self,
                                          action: #selector(scopeChanged(_:)))
        scopeControl.translatesAutoresizingMaskIntoConstraints = false
        scopeControl.selectedSegment = 0
        contentView.addSubview(scopeControl)

        // Results table
        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder

        tableView = NSTableView()
        tableView.headerView = nil
        tableView.rowHeight = 44
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(tableDoubleClicked(_:))

        let column = NSTableColumn(identifier: .init("result"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        scrollView.documentView = tableView
        contentView.addSubview(scrollView)

        // Status label
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        contentView.addSubview(statusLabel)

        // Layout
        let pad: CGFloat = 12
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: contentView.topAnchor, constant: pad),
            searchField.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: pad),
            searchField.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -pad),

            scopeControl.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            scopeControl.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: pad),

            scrollView.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: pad),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -pad),
            scrollView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -6),

            statusLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: pad),
            statusLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -pad),
            statusLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
        ])
    }

    // MARK: - Actions

    @objc private func scopeChanged(_ sender: Any?) {
        runSearch()
    }

    @objc private func tableDoubleClicked(_ sender: Any?) {
        let row = tableView.clickedRow
        guard row >= 0, row < results.count else { return }
        navigateToResult(results[row])
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidChange(_ notification: Notification) {
        // Debounce 200 ms
        searchWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.runSearch()
        }
        searchWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    // MARK: - Search

    private var currentScope: SearchScope {
        SearchScope(rawValue: scopeControl.selectedSegment) ?? .openWindows
    }

    private func runSearch() {
        let query = searchField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            results = []
            tableView.reloadData()
            statusLabel.stringValue = ""
            return
        }

        let scope = currentScope

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var newResults: [SearchResult] = []
            let lowerQuery = query.lowercased()

            // 1. Open documents
            let openDocs = DispatchQueue.main.sync {
                NSDocumentController.shared.documents.compactMap { $0 as? NoteDocument }
            }

            for doc in openDocs {
                let text = DispatchQueue.main.sync { doc.currentContent() }
                let fileName = DispatchQueue.main.sync { doc.displayName ?? "Untitled" }
                let filePath = DispatchQueue.main.sync { doc.fileURL?.path ?? "" }
                let matches = self.searchText(text, query: lowerQuery,
                                               fileName: fileName,
                                               filePath: filePath,
                                               document: doc)
                newResults.append(contentsOf: matches)
            }

            // 2. All notes (files in ~/Notes/ + recent that aren't open)
            if scope == .allNotes {
                let openPaths = Set(openDocs.compactMap { doc in
                    DispatchQueue.main.sync { doc.fileURL?.path }
                })
                let managedDir = DocumentController.managedNotesDirectory

                // Managed directory
                if let files = try? FileManager.default.contentsOfDirectory(
                    at: managedDir, includingPropertiesForKeys: nil) {
                    for url in files where url.pathExtension == "txt" {
                        guard !openPaths.contains(url.path) else { continue }
                        if let text = try? String(contentsOf: url, encoding: .utf8) {
                            let matches = self.searchText(text, query: lowerQuery,
                                                          fileName: url.lastPathComponent,
                                                          filePath: url.path,
                                                          document: nil)
                            newResults.append(contentsOf: matches)
                        }
                    }
                }

                // Recent documents not already covered
                let recentURLs = DispatchQueue.main.sync {
                    NSDocumentController.shared.recentDocumentURLs
                }
                for url in recentURLs {
                    let path = url.path
                    guard !openPaths.contains(path),
                          !path.hasPrefix(managedDir.path) else { continue }
                    if let text = try? String(contentsOf: url, encoding: .utf8) {
                        let matches = self.searchText(text, query: lowerQuery,
                                                      fileName: url.lastPathComponent,
                                                      filePath: url.path,
                                                      document: nil)
                        newResults.append(contentsOf: matches)
                    }
                }
            }

            DispatchQueue.main.async {
                self.results = newResults
                self.tableView.reloadData()
                let fileCount = Set(newResults.map(\.filePath)).count
                if newResults.isEmpty {
                    self.statusLabel.stringValue = "No results"
                } else {
                    self.statusLabel.stringValue =
                        "\(newResults.count) result\(newResults.count == 1 ? "" : "s") in \(fileCount) file\(fileCount == 1 ? "" : "s")"
                }
            }
        }
    }

    private func searchText(_ text: String,
                            query: String,
                            fileName: String,
                            filePath: String,
                            document: NoteDocument?) -> [SearchResult] {
        var matches: [SearchResult] = []
        let lines = text.components(separatedBy: .newlines)
        for (i, line) in lines.enumerated() {
            if line.lowercased().contains(query) {
                matches.append(SearchResult(
                    filePath: filePath,
                    fileName: fileName,
                    lineNumber: i + 1,
                    lineContent: line.trimmingCharacters(in: .whitespaces),
                    document: document
                ))
            }
        }
        return matches
    }

    // MARK: - Navigate

    private func navigateToResult(_ result: SearchResult) {
        let url = URL(fileURLWithPath: result.filePath)
        NSDocumentController.shared.openDocument(withContentsOf: url,
                                                  display: true) { doc, _, _ in
            guard let noteDoc = doc as? NoteDocument,
                  let wc = noteDoc.windowControllers.first as? NoteWindowController
            else { return }

            wc.window?.makeKeyAndOrderFront(nil)

            // Select the matching line
            let text = wc.textView.string as NSString
            let lines = text.components(separatedBy: "\n")
            var charOffset = 0
            for (i, line) in lines.enumerated() {
                if i == result.lineNumber - 1 {
                    let range = NSRange(location: charOffset, length: line.count)
                    wc.textView.scrollRangeToVisible(range)
                    wc.textView.setSelectedRange(range)
                    break
                }
                charOffset += line.count + 1
            }
        }
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        results.count
    }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView,
                   viewFor tableColumn: NSTableColumn?,
                   row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("ResultCell")
        let cell: ResultCellView
        if let reused = tableView.makeView(withIdentifier: id, owner: self) as? ResultCellView {
            cell = reused
        } else {
            cell = ResultCellView()
            cell.identifier = id
        }
        let r = results[row]
        cell.configure(fileName: r.fileName, lineNumber: r.lineNumber, lineContent: r.lineContent)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard row >= 0, row < results.count else { return }
        navigateToResult(results[row])
    }
}

// MARK: - Result Cell View

private class ResultCellView: NSTableCellView {
    private let locationLabel = NSTextField(labelWithString: "")
    private let contentLabel = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)

        locationLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        locationLabel.textColor = .labelColor
        locationLabel.lineBreakMode = .byTruncatingMiddle

        contentLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        contentLabel.textColor = .secondaryLabelColor
        contentLabel.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [locationLabel, contentLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(fileName: String, lineNumber: Int, lineContent: String) {
        locationLabel.stringValue = "\(fileName):\(lineNumber)"
        contentLabel.stringValue = lineContent
    }
}
