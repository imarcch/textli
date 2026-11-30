import Cocoa
import UniformTypeIdentifiers

// MARK: - Textansicht mit klickbaren Checkboxen

final class EditorTextView: NSTextView {
    /// Wird mit dem Zeichenindex unter dem Mausklick aufgerufen. true = Klick wurde behandelt.
    var checkboxClick: ((Int) -> Bool)?

    override func mouseDown(with event: NSEvent) {
        if let handler = checkboxClick, let lm = layoutManager, let tc = textContainer, event.clickCount == 1 {
            var p = convert(event.locationInWindow, from: nil)
            p.x -= textContainerOrigin.x
            p.y -= textContainerOrigin.y
            let index = lm.characterIndex(for: p, in: tc, fractionOfDistanceBetweenInsertionPoints: nil)
            if index < (string as NSString).length {
                let glyph = lm.glyphIndexForCharacter(at: index)
                let rect = lm.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: tc)
                if rect.insetBy(dx: -2, dy: -2).contains(p), handler(index) { return }
            }
        }
        super.mouseDown(with: event)
    }
}

// MARK: - Editorbereich: Milchglas, Farbfläche, Text und Statusleiste

final class EditorContainer: NSView {
    let blurView = NSVisualEffectView()
    let tintView = NSView()
    let scrollView: NSScrollView
    let statusLabel = NSTextField(labelWithString: "")

    var showsStatus = true {
        didSet {
            statusLabel.isHidden = !showsStatus
            needsLayout = true
        }
    }

    init(scrollView: NSScrollView, frame: NSRect) {
        self.scrollView = scrollView
        super.init(frame: frame)
        blurView.blendingMode = .behindWindow
        blurView.material = .underWindowBackground
        blurView.state = .active
        tintView.wantsLayer = true
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.alignment = .center
        statusLabel.lineBreakMode = .byTruncatingTail
        for v in [blurView, tintView, scrollView, statusLabel] as [NSView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        blurView.frame = bounds
        tintView.frame = bounds
        let barHeight: CGFloat = showsStatus ? 24 : 0
        scrollView.frame = NSRect(x: 0, y: barHeight, width: bounds.width, height: max(0, bounds.height - barHeight))
        statusLabel.frame = NSRect(x: 12, y: 4, width: max(0, bounds.width - 24), height: 16)
        if let tv = scrollView.documentView as? NSTextView {
            tv.setFrameSize(NSSize(width: scrollView.contentSize.width, height: tv.frame.height))
        }
    }
}

// MARK: - Seitenleiste mit allen .txt-Dateien des Notizen-Ordners

final class SidebarView: NSVisualEffectView, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private var files: [(url: URL, date: Date)] = []
    private var suppressSelection = false
    var onSelect: ((URL) -> Void)?

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 400))
        material = .sidebar
        blendingMode = .behindWindow
        state = .followsWindowActiveState

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 42
        table.style = .sourceList
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self

        let scroll = NSScrollView(frame: bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func reload(selecting current: URL?) {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: Prefs.saveFolder,
                                                                  includingPropertiesForKeys: keys,
                                                                  options: [.skipsHiddenFiles])) ?? []
        files = items
            .filter { $0.pathExtension.lowercased() == "txt" }
            .map { url -> (url: URL, date: Date) in
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (url: url, date: date ?? .distantPast)
            }
            .sorted { $0.date > $1.date }

        suppressSelection = true
        table.reloadData()
        if let current,
           let i = files.firstIndex(where: { $0.url.standardizedFileURL == current.standardizedFileURL }) {
            table.selectRowIndexes(IndexSet(integer: i), byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
        suppressSelection = false
    }

    func numberOfRows(in tableView: NSTableView) -> Int { files.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = id
            let field = NSTextField(labelWithString: "")
            field.maximumNumberOfLines = 2
            field.lineBreakMode = .byTruncatingTail
            field.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([
                field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }
        let file = files[row]
        let title = NSMutableAttributedString(
            string: file.url.deletingPathExtension().lastPathComponent,
            attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.labelColor])
        title.append(NSAttributedString(
            string: "\n" + Self.dateFormatter.string(from: file.date),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
        cell.textField?.attributedStringValue = title
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !suppressSelection, table.selectedRow >= 0, table.selectedRow < files.count else { return }
        onSelect?(files[table.selectedRow].url)
    }
}

// MARK: - Ein Editor-Fenster

final class EditorController: NSWindowController, NSWindowDelegate, NSTextViewDelegate, NSMenuItemValidation {
    private(set) var textView: EditorTextView!
    private var container: EditorContainer!
    private let sidebar = SidebarView()
    private let split = NSSplitView()

    var fileURL: URL? { didSet { updateTitle() } }
    /// Kennung des Entwurfs für noch nie gespeicherte Notizen
    private(set) var draftID: String?
    var isDirty = false { didSet { window?.isDocumentEdited = isDirty } }
    var onClose: ((EditorController) -> Void)?

    private var focusMode = false
    private var autosaveWork: DispatchWorkItem?

    var isEmptyAndUntouched: Bool { fileURL == nil && !isDirty && textView.string.isEmpty }

    init() {
        let frame = NSRect(x: 0, y: 0, width: 720, height: 520)
        let window = NSWindow(contentRect: frame,
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 320, height: 200)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.tabbingIdentifier = "TextliEditor"
        window.tabbingMode = .automatic
        super.init(window: window)
        window.delegate = self

        // Textansicht
        let scroll = NSScrollView(frame: frame)
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        let tv = EditorTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.usesFontPanel = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false   // Links erkennen wir selbst
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        tv.delegate = self
        tv.checkboxClick = { [weak self] index in self?.toggleCheckbox(at: index) ?? false }
        scroll.documentView = tv
        textView = tv

        container = EditorContainer(scrollView: scroll, frame: frame)

        // Seitenleiste | Editor
        split.frame = frame
        split.isVertical = true
        split.dividerStyle = .thin
        split.addArrangedSubview(sidebar)
        split.addArrangedSubview(container)
        split.setHoldingPriority(NSLayoutConstraint.Priority(260), forSubviewAt: 0)
        sidebar.isHidden = true
        sidebar.onSelect = { [weak self] url in AppDelegate.shared.openFile(url, preferredEditor: self) }

        window.contentView = split
        window.initialFirstResponder = tv

        updateTitle()
        applyTheme()
        applyPrefs()
        updateStatus()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(applyTheme), name: ThemeManager.didChange, object: nil)
        nc.addObserver(self, selector: #selector(applyPrefs), name: .prefsChanged, object: nil)
        nc.addObserver(self, selector: #selector(reloadSidebar), name: .filesChanged, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func updateTitle() {
        window?.title = fileURL?.lastPathComponent ?? "Ohne Titel"
        window?.representedURL = fileURL
    }

    // MARK: Inhalt laden

    static func readText(from url: URL) throws -> String {
        if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        return try String(contentsOf: url, encoding: .isoLatin1)
    }

    func setContent(_ text: String, url: URL) {
        autosaveWork?.cancel()
        deleteDraft()
        textView.string = text
        fileURL = url
        isDirty = false
        textView.undoManager?.removeAllActions()
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        applyTheme()
        updateStatus()
        reloadSidebar()
    }

    /// Stellt einen ungespeicherten Entwurf wieder her
    func loadDraft(_ text: String, id: String) {
        textView.string = text
        draftID = id
        fileURL = nil
        isDirty = true
        textView.undoManager?.removeAllActions()
        applyTheme()
        updateStatus()
    }

    // MARK: Theme & Einstellungen anwenden

    @objc func applyTheme() {
        let t = ThemeManager.shared.theme
        let bg = t.backgroundColor
        let font = t.nsFont

        window?.appearance = NSAppearance(named: bg.isDark ? .darkAqua : .aqua)
        container.blurView.isHidden = !t.blur
        container.tintView.layer?.backgroundColor = bg.withAlphaComponent(t.opacity).cgColor
        container.statusLabel.textColor = t.textColor.withAlphaComponent(0.5)
        window?.invalidateShadow()

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = t.lineHeight
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: t.textColor, .paragraphStyle: paragraph]

        textView.font = font
        textView.textColor = t.textColor
        textView.insertionPointColor = t.accentColor
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = attrs
        textView.selectedTextAttributes = [.backgroundColor: t.accentColor.withAlphaComponent(0.3)]
        textView.linkTextAttributes = [
            .foregroundColor: t.accentColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        if let storage = textView.textStorage, storage.length > 0 {
            storage.addAttributes(attrs, range: NSRange(location: 0, length: storage.length))
        }
        decorate()
        updateInsets()
    }

    @objc func applyPrefs() {
        let showSidebar = Prefs.showSidebar && !focusMode
        if sidebar.isHidden == showSidebar {
            sidebar.isHidden = !showSidebar
            split.adjustSubviews()
            if showSidebar {
                split.setPosition(220, ofDividerAt: 0)
                reloadSidebar()
            }
        }
        container.showsStatus = Prefs.showStatusBar && !focusMode
        updateStatus()
        updateInsets()
    }

    @objc func reloadSidebar() {
        guard !sidebar.isHidden else { return }
        sidebar.reload(selecting: fileURL)
    }

    /// Seitenränder; im Fokus-Modus wird die Textbreite auf ca. 720 pt begrenzt
    private func updateInsets() {
        let t = ThemeManager.shared.theme
        var horizontal = CGFloat(t.padding)
        if focusMode {
            horizontal = max(horizontal, (container.scrollView.contentSize.width - 720) / 2)
        }
        textView.textContainerInset = NSSize(width: horizontal, height: max(10, CGFloat(t.padding) * 0.6))
    }

    // MARK: Textänderungen

    func textDidChange(_ notification: Notification) {
        isDirty = true
        decorate()
        updateStatus()
        scheduleAutosave()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        updateStatus()
    }

    private func updateStatus() {
        guard let container, container.showsStatus else { return }
        let text = textView.string
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        var status = "\(words) \(words == 1 ? "Wort" : "Wörter") · \(text.count) Zeichen"
        let sel = textView.selectedRange()
        if sel.length > 0, NSMaxRange(sel) <= (text as NSString).length {
            let part = (text as NSString).substring(with: sel)
            let w = part.split(whereSeparator: { $0.isWhitespace }).count
            status += "  —  Auswahl: \(w) \(w == 1 ? "Wort" : "Wörter"), \(part.count) Zeichen"
        }
        container.statusLabel.stringValue = status
    }

    // MARK: Links & Checkboxen hervorheben (nur Anzeige)

    private static let linkDetector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    private static let checkboxRegex = try! NSRegularExpression(pattern: "^([ \\t]*)- \\[([ xX])\\] (.*)$",
                                                                options: [.anchorsMatchLines])

    private func decorate() {
        guard let storage = textView.textStorage else { return }
        let t = ThemeManager.shared.theme
        let string = storage.string
        let full = NSRange(location: 0, length: storage.length)

        storage.beginEditing()
        storage.removeAttribute(.link, range: full)
        storage.removeAttribute(.strikethroughStyle, range: full)
        storage.addAttribute(.foregroundColor, value: t.textColor, range: full)
        for match in Self.linkDetector.matches(in: string, range: full) {
            if let url = match.url { storage.addAttribute(.link, value: url, range: match.range) }
        }
        for match in Self.checkboxRegex.matches(in: string, range: full) {
            let indent = match.range(at: 1)
            let box = NSRange(location: indent.location + indent.length + 2, length: 3)   // "[ ]"
            storage.addAttribute(.foregroundColor, value: t.accentColor, range: box)
            let mark = (string as NSString).substring(with: match.range(at: 2))
            if mark.lowercased() == "x" {
                let content = match.range(at: 3)
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
                storage.addAttribute(.foregroundColor, value: t.textColor.withAlphaComponent(0.45), range: content)
            }
        }
        storage.endEditing()

        // Weitertippen soll weder Link noch Durchstreichung übernehmen
        textView.typingAttributes.removeValue(forKey: .link)
        textView.typingAttributes.removeValue(forKey: .strikethroughStyle)
        textView.typingAttributes[.foregroundColor] = t.textColor
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
        if let url { NSWorkspace.shared.open(url) }
        return true
    }

    /// Klick auf [ ] bzw. [x] schaltet den Haken um
    private func toggleCheckbox(at index: Int) -> Bool {
        let ns = textView.string as NSString
        guard index < ns.length else { return false }
        let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
        let line = ns.substring(with: lineRange)
        guard let m = Self.checkboxRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
        else { return false }
        let markLocal = m.range(at: 2).location
        let boxStart = lineRange.location + markLocal - 1
        guard index >= boxStart, index <= boxStart + 2 else { return false }
        let current = (line as NSString).substring(with: m.range(at: 2))
        replace(NSRange(location: lineRange.location + markLocal, length: 1),
                with: current == " " ? "x" : " ",
                select: textView.selectedRange())
        return true
    }

    // MARK: Text ersetzen (mit Rückgängig)

    private func replace(_ range: NSRange, with string: String, select: NSRange? = nil) {
        guard textView.shouldChangeText(in: range, replacementString: string) else { return }
        textView.textStorage?.replaceCharacters(in: range, with: string)
        textView.didChangeText()
        if let select { textView.setSelectedRange(select) }
    }

    // MARK: Link einfügen (⌘K)

    @objc func insertLink(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Link einfügen"
        alert.informativeText = "Adresse eingeben, z. B. www.beispiel.ch"
        alert.addButton(withTitle: "Einfügen")
        alert.addButton(withTitle: "Abbrechen")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = "https://"
        if let clip = NSPasteboard.general.string(forType: .string),
           clip.hasPrefix("http") || clip.hasPrefix("www.") {
            field.stringValue = clip.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var address = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return }
        if !address.contains("://") && !address.hasPrefix("mailto:") { address = "https://" + address }
        let sel = textView.selectedRange()
        replace(sel, with: address, select: NSRange(location: sel.location + (address as NSString).length, length: 0))
        window?.makeFirstResponder(textView)
    }

    // MARK: Listen: „- “, „* “, „1. “ und Checklisten „- [ ] “

    private static let listRegex = try! NSRegularExpression(pattern: "^([ \\t]*)(- \\[[ xX]\\] |[-*•] |(\\d{1,3})([.)]) )")

    private struct ListLine {
        let lineStart: Int
        let indent: String
        let prefixLength: Int
        let content: String
        let cursor: Int
        let next: String
    }

    private func listLine() -> ListLine? {
        let sel = textView.selectedRange()
        guard sel.length == 0 else { return nil }
        let ns = textView.string as NSString
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        var line = ns.substring(with: lineRange)
        if line.hasSuffix("\n") { line.removeLast() }
        let l = line as NSString
        guard let m = Self.listRegex.firstMatch(in: line, range: NSRange(location: 0, length: l.length)) else { return nil }

        let marker = l.substring(with: m.range(at: 2))
        let next: String
        if m.range(at: 3).location != NSNotFound, let n = Int(l.substring(with: m.range(at: 3))) {
            next = "\(n + 1)\(l.substring(with: m.range(at: 4))) "
        } else if marker.hasPrefix("- [") {
            next = "- [ ] "
        } else {
            next = marker
        }
        return ListLine(lineStart: lineRange.location,
                        indent: l.substring(with: m.range(at: 1)),
                        prefixLength: m.range.length,
                        content: l.substring(from: m.range.length),
                        cursor: sel.location - lineRange.location,
                        next: next)
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):  return handleNewlineInList()
        case #selector(NSResponder.deleteBackward(_:)): return handleBackspaceInList()
        case #selector(NSResponder.insertTab(_:)):      return handleTabInList(outdent: false)
        case #selector(NSResponder.insertBacktab(_:)):  return handleTabInList(outdent: true)
        default: return false
        }
    }

    /// Enter: nächster Listenpunkt. Bei leerem Punkt: ausrücken bzw. Liste beenden (2× Enter).
    private func handleNewlineInList() -> Bool {
        guard let l = listLine(), l.cursor >= l.prefixLength else { return false }
        if l.content.trimmingCharacters(in: .whitespaces).isEmpty {
            if !l.indent.isEmpty {
                _ = outdent(l)
            } else {
                replace(NSRange(location: l.lineStart, length: l.prefixLength), with: "",
                        select: NSRange(location: l.lineStart, length: 0))
            }
        } else {
            let sel = textView.selectedRange()
            let insertion = "\n" + l.indent + l.next
            replace(sel, with: insertion, select: NSRange(location: sel.location + (insertion as NSString).length, length: 0))
        }
        return true
    }

    /// Backspace direkt hinter dem Aufzählungszeichen: Zeichen entfernen, Liste beenden.
    private func handleBackspaceInList() -> Bool {
        guard let l = listLine(), l.cursor == l.prefixLength else { return false }
        let indentLength = (l.indent as NSString).length
        replace(NSRange(location: l.lineStart + indentLength, length: l.prefixLength - indentLength), with: "",
                select: NSRange(location: l.lineStart + indentLength, length: 0))
        return true
    }

    /// Tab / ⇧Tab in einer Listenzeile: ein- bzw. ausrücken.
    private func handleTabInList(outdent shouldOutdent: Bool) -> Bool {
        guard let l = listLine() else { return false }
        if shouldOutdent { return outdent(l) }
        let sel = textView.selectedRange()
        replace(NSRange(location: l.lineStart, length: 0), with: "\t",
                select: NSRange(location: sel.location + 1, length: 0))
        return true
    }

    private func outdent(_ l: ListLine) -> Bool {
        var remove = 0
        if l.indent.hasPrefix("\t") {
            remove = 1
        } else {
            remove = min(4, l.indent.prefix(while: { $0 == " " }).count)
        }
        guard remove > 0 else { return true }
        let sel = textView.selectedRange()
        replace(NSRange(location: l.lineStart, length: remove), with: "",
                select: NSRange(location: max(l.lineStart, sel.location - remove), length: 0))
        return true
    }

    // MARK: Zeilen verschieben & duplizieren

    @objc func moveLineUp(_ sender: Any?) {
        let ns = textView.string as NSString
        let sel = textView.selectedRange()
        let block = ns.lineRange(for: sel)
        guard block.location > 0 else { NSSound.beep(); return }
        let prev = ns.lineRange(for: NSRange(location: block.location - 1, length: 0))
        var blockText = ns.substring(with: block)
        var prevText = ns.substring(with: prev)
        if !blockText.hasSuffix("\n") {
            blockText += "\n"
            prevText.removeLast()
        }
        replace(NSRange(location: prev.location, length: prev.length + block.length),
                with: blockText + prevText,
                select: NSRange(location: prev.location + (sel.location - block.location), length: sel.length))
    }

    @objc func moveLineDown(_ sender: Any?) {
        let ns = textView.string as NSString
        let sel = textView.selectedRange()
        let block = ns.lineRange(for: sel)
        let end = NSMaxRange(block)
        guard end < ns.length else { NSSound.beep(); return }
        let next = ns.lineRange(for: NSRange(location: end, length: 0))
        var blockText = ns.substring(with: block)
        var nextText = ns.substring(with: next)
        if !nextText.hasSuffix("\n") {
            nextText += "\n"
            blockText.removeLast()
        }
        let nextLength = (nextText as NSString).length
        replace(NSRange(location: block.location, length: block.length + next.length),
                with: nextText + blockText,
                select: NSRange(location: sel.location + nextLength, length: sel.length))
    }

    @objc func duplicateLine(_ sender: Any?) {
        let ns = textView.string as NSString
        let sel = textView.selectedRange()
        let block = ns.lineRange(for: sel)
        let text = ns.substring(with: block)
        let insertion = text.hasSuffix("\n") ? text : "\n" + text
        let offset = (insertion as NSString).length
        replace(NSRange(location: NSMaxRange(block), length: 0), with: insertion,
                select: NSRange(location: sel.location + offset, length: sel.length))
    }

    // MARK: Speichern

    @objc func saveDocument(_ sender: Any?) { save() }
    @objc func saveDocumentAs(_ sender: Any?) { save(askForName: true) }

    /// Gibt true zurück, wenn gespeichert wurde.
    @discardableResult
    func save(askForName: Bool = false, reportErrors: Bool = true) -> Bool {
        var target = fileURL
        if target == nil || askForName {
            guard let url = askForSaveURL() else { return false }
            target = url
        }
        guard let url = target else { return false }
        do {
            try textView.string.write(to: url, atomically: true, encoding: .utf8)
            fileURL = url
            isDirty = false
            deleteDraft()
            Recents.add(url)
            NotificationCenter.default.post(name: .filesChanged, object: nil)
            return true
        } catch {
            if reportErrors {
                let alert = NSAlert()
                alert.alertStyle = .critical
                alert.messageText = "Die Datei konnte nicht gespeichert werden."
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            return false
        }
    }

    /// Fragt nach einem Dateinamen und liefert den Pfad im Speicherort.
    private func askForSaveURL() -> URL? {
        let folder = Prefs.saveFolder
        let folderName = FileManager.default.displayName(atPath: folder.path)
        let suggestion = fileURL?.deletingPathExtension().lastPathComponent ?? ""
        while true {
            let alert = NSAlert()
            alert.messageText = "In „\(folderName)“ speichern"
            alert.informativeText = "Wie soll die Datei heissen?"
            alert.addButton(withTitle: "Speichern")
            alert.addButton(withTitle: "Abbrechen")
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            field.placeholderString = "Dateiname"
            field.stringValue = suggestion
            alert.accessoryView = field
            alert.window.initialFirstResponder = field

            guard alert.runModal() == .alertFirstButtonReturn else { return nil }

            var name = field.stringValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            while name.hasPrefix(".") { name.removeFirst() }
            if name.isEmpty { NSSound.beep(); continue }
            if !name.lowercased().hasSuffix(".txt") { name += ".txt" }

            let url = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path), url != fileURL {
                let confirm = NSAlert()
                confirm.alertStyle = .warning
                confirm.messageText = "„\(name)“ gibt es dort schon."
                confirm.informativeText = "Möchtest du die bestehende Datei ersetzen?"
                confirm.addButton(withTitle: "Ersetzen")
                confirm.addButton(withTitle: "Anderer Name")
                if confirm.runModal() != .alertFirstButtonReturn { continue }
            }
            return url
        }
    }

    // MARK: Automatisch speichern & Entwürfe

    private func scheduleAutosave() {
        autosaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.autosaveNow() }
        autosaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    func autosaveNow() {
        autosaveWork?.cancel()
        if fileURL != nil {
            if isDirty && Prefs.autosave { save(reportErrors: false) }
        } else if !textView.string.isEmpty {
            writeDraft()
        }
        AppDelegate.shared.saveSession()
    }

    /// Ungespeicherte Notiz als Entwurf sichern (wird beim nächsten Start wiederhergestellt)
    func writeDraft() {
        guard fileURL == nil, !textView.string.isEmpty else { return }
        if draftID == nil { draftID = UUID().uuidString }
        guard let id = draftID else { return }
        try? textView.string.write(to: draftsURL.appendingPathComponent(id + ".txt"), atomically: true, encoding: .utf8)
    }

    func deleteDraft() {
        if let id = draftID {
            try? FileManager.default.removeItem(at: draftsURL.appendingPathComponent(id + ".txt"))
        }
        draftID = nil
    }

    // MARK: Schliessen

    /// Fragt bei ungespeicherten Änderungen nach. true = Fenster darf zu.
    func confirmDiscardOrSave() -> Bool {
        guard isDirty else { return true }
        if fileURL == nil && textView.string.isEmpty { return true }
        if let w = window {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        }
        let alert = NSAlert()
        alert.messageText = "Änderungen an „\(window?.title ?? "Ohne Titel")“ speichern?"
        alert.informativeText = "Wenn du nicht speicherst, gehen deine Änderungen verloren."
        alert.addButton(withTitle: "Speichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Nicht speichern")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if fileURL != nil && isDirty && Prefs.autosave { return save() }
        return confirmDiscardOrSave()
    }

    func windowWillClose(_ notification: Notification) {
        autosaveWork?.cancel()
        if fileURL == nil && !AppDelegate.shared.isTerminating { deleteDraft() }
        onClose?(self)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        reloadSidebar()
        // Tableiste mit „+“ immer anzeigen, auch bei nur einem Tab
        if let w = window, let group = w.tabGroup, !group.isTabBarVisible {
            w.toggleTabBar(nil)
        }
    }

    func windowDidResize(_ notification: Notification) {
        updateInsets()
    }

    // MARK: Fokus-Modus

    @objc func toggleFocusMode(_ sender: Any?) {
        guard let w = window else { return }
        focusMode.toggle()
        if focusMode != w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
        applyPrefs()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        if focusMode {
            focusMode = false
            applyPrefs()
        }
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        updateInsets()
    }

    // MARK: Immer im Vordergrund

    @objc func toggleFloating(_ sender: Any?) {
        guard let w = window else { return }
        w.level = (w.level == .floating) ? .normal : .floating
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleFloating(_:)):
            menuItem.state = window?.level == .floating ? .on : .off
        case #selector(toggleFocusMode(_:)):
            menuItem.state = focusMode ? .on : .off
        default:
            break
        }
        return true
    }

    // MARK: Drucken & PDF

    private func makePrintView(for info: NSPrintInfo) -> NSTextView {
        let t = ThemeManager.shared.theme
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = t.lineHeight
        view.textStorage?.setAttributedString(NSAttributedString(string: textView.string, attributes: [
            .font: t.nsFont, .foregroundColor: NSColor.black, .paragraphStyle: paragraph,
        ]))
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainer?.widthTracksTextView = true
        if let lm = view.layoutManager, let tc = view.textContainer { lm.ensureLayout(for: tc) }
        view.sizeToFit()
        return view
    }

    private func printInfo() -> NSPrintInfo {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.isVerticallyCentered = false
        return info
    }

    @objc func printText(_ sender: Any?) {
        guard let w = window else { return }
        let info = printInfo()
        let op = NSPrintOperation(view: makePrintView(for: info), printInfo: info)
        op.jobTitle = w.title
        op.runModal(for: w, delegate: nil, didRun: nil, contextInfo: nil)
    }

    @objc func exportPDF(_ sender: Any?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = (fileURL?.deletingPathExtension().lastPathComponent ?? "Ohne Titel") + ".pdf"
        panel.directoryURL = Prefs.saveFolder
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let info = printInfo()
        info.jobDisposition = .save
        info.dictionary().setObject(url, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)
        let op = NSPrintOperation(view: makePrintView(for: info), printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        if op.run() { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}
