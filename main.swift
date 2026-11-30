import Cocoa
import UniformTypeIdentifiers

let appName = "Textli"
let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]

// MARK: - Ein Editor-Fenster

final class EditorController: NSWindowController, NSWindowDelegate, NSTextViewDelegate {
    private(set) var textView: NSTextView!
    var fileURL: URL? { didSet { updateTitle() } }
    var isDirty = false { didSet { window?.isDocumentEdited = isDirty } }
    var onClose: ((EditorController) -> Void)?

    var isEmptyAndUntouched: Bool { fileURL == nil && !isDirty && textView.string.isEmpty }

    private let blurView = NSVisualEffectView()
    private let tintView = NSView()

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 500),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 300, height: 200)
        window.isReleasedWhenClosed = false
        // Durchgehende Farbe bis in die Titelleiste, Transparenz möglich
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        super.init(window: window)
        window.delegate = self

        // Ebenen: Milchglas → Farbfläche → Text
        let container = NSView(frame: window.contentLayoutRect)
        blurView.blendingMode = .behindWindow
        blurView.material = .underWindowBackground
        blurView.state = .active
        tintView.wantsLayer = true

        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        for v in [blurView, tintView, scroll] as [NSView] {
            v.frame = container.bounds
            v.autoresizingMask = [.width, .height]
            container.addSubview(v)
        }

        let tv = scroll.documentView as! NSTextView
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        tv.isAutomaticLinkDetectionEnabled = false   // wir erkennen Links selbst
        tv.delegate = self
        textView = tv
        window.contentView = container
        window.initialFirstResponder = tv
        updateTitle()
        applyTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(applyTheme),
                                               name: ThemeManager.didChange, object: nil)
    }

    // MARK: Theme anwenden

    @objc func applyTheme() {
        let t = ThemeManager.shared.theme
        let bg = t.backgroundColor
        let font = t.nsFont

        window?.appearance = NSAppearance(named: bg.isDark ? .darkAqua : .aqua)
        blurView.isHidden = !t.blur
        tintView.layer?.backgroundColor = bg.withAlphaComponent(t.opacity).cgColor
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
        textView.textContainerInset = NSSize(width: t.padding, height: max(10, t.padding * 0.6))
        if let storage = textView.textStorage, storage.length > 0 {
            storage.addAttributes(attrs, range: NSRange(location: 0, length: storage.length))
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func updateTitle() {
        window?.title = fileURL?.lastPathComponent ?? "Ohne Titel"
        window?.representedURL = fileURL
    }

    static func readText(from url: URL) throws -> String {
        if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        return try String(contentsOf: url, encoding: .isoLatin1)
    }

    func setContent(_ text: String, url: URL) {
        textView.string = text
        fileURL = url
        isDirty = false
        textView.undoManager?.removeAllActions()
        applyTheme()
        highlightLinks()
    }

    func textDidChange(_ notification: Notification) {
        isDirty = true
        highlightLinks()
    }

    // MARK: Klickbare Links

    private static let linkDetector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Markiert alle URLs im Text als klickbare Links (nur Anzeige – die Datei bleibt reiner Text).
    private func highlightLinks() {
        guard let storage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.removeAttribute(.link, range: full)
        for match in Self.linkDetector.matches(in: storage.string, range: full) {
            if let url = match.url { storage.addAttribute(.link, value: url, range: match.range) }
        }
        storage.endEditing()
        // Weitertippen direkt nach einem Link soll keinen Link erzeugen
        textView.typingAttributes.removeValue(forKey: .link)
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
        if let url { NSWorkspace.shared.open(url) }
        return true
    }

    /// ⌘K: Link einfügen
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
        textView.insertText(address, replacementRange: textView.selectedRange())
        window?.makeFirstResponder(textView)
    }

    // MARK: Aufzählungen mit „- “

    private static let bulletRegex = try! NSRegularExpression(pattern: "^([ \\t]*)- ")

    /// Infos zur Zeile, in der der Cursor steht – nur wenn sie mit „- “ beginnt.
    private func bulletLine() -> (lineStart: Int, indent: Int, prefixLength: Int, content: String, cursor: Int)? {
        let sel = textView.selectedRange()
        guard sel.length == 0 else { return nil }
        let ns = textView.string as NSString
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        var line = ns.substring(with: lineRange)
        if line.hasSuffix("\n") { line.removeLast() }
        let lineNS = line as NSString
        guard let m = Self.bulletRegex.firstMatch(in: line, range: NSRange(location: 0, length: lineNS.length)) else { return nil }
        let prefixLength = m.range.length
        let content = lineNS.substring(from: prefixLength)
        return (lineRange.location, m.range(at: 1).length, prefixLength, content, sel.location - lineRange.location)
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):  return handleNewlineInList()
        case #selector(NSResponder.deleteBackward(_:)): return handleBackspaceInList()
        default: return false
        }
    }

    /// Enter: neuer Listenpunkt – oder, bei leerem Punkt (2× Enter), Liste beenden.
    private func handleNewlineInList() -> Bool {
        guard let line = bulletLine(), line.cursor >= line.prefixLength else { return false }
        if line.content.trimmingCharacters(in: .whitespaces).isEmpty {
            // leerer Listenpunkt → „- “ entfernen, Liste ist zu Ende
            textView.insertText("", replacementRange: NSRange(location: line.lineStart, length: line.prefixLength))
        } else {
            let indent = (textView.string as NSString)
                .substring(with: NSRange(location: line.lineStart, length: line.indent))
            textView.insertText("\n" + indent + "- ", replacementRange: textView.selectedRange())
        }
        return true
    }

    /// Backspace direkt hinter „- “: Aufzählungszeichen entfernen, Liste beenden.
    private func handleBackspaceInList() -> Bool {
        guard let line = bulletLine(), line.cursor == line.prefixLength else { return false }
        textView.insertText("", replacementRange: NSRange(location: line.lineStart + line.indent, length: 2))
        return true
    }

    // MARK: Speichern

    @objc func saveDocument(_ sender: Any?) { _ = save() }
    @objc func saveDocumentAs(_ sender: Any?) { _ = save(askForName: true) }

    /// Gibt true zurück, wenn gespeichert wurde.
    @discardableResult
    func save(askForName: Bool = false) -> Bool {
        var target = fileURL
        if target == nil || askForName {
            guard let url = askForDesktopURL() else { return false }
            target = url
        }
        do {
            try textView.string.write(to: target!, atomically: true, encoding: .utf8)
            fileURL = target
            isDirty = false
            return true
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Die Datei konnte nicht gespeichert werden."
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return false
        }
    }

    /// Fragt nach einem Dateinamen und liefert den Pfad auf dem Schreibtisch.
    private func askForDesktopURL() -> URL? {
        let suggestion = fileURL?.deletingPathExtension().lastPathComponent ?? ""
        while true {
            let alert = NSAlert()
            alert.messageText = "Auf dem Schreibtisch speichern"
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

            let url = desktopURL.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path), url != fileURL {
                let confirm = NSAlert()
                confirm.alertStyle = .warning
                confirm.messageText = "„\(name)“ gibt es auf dem Schreibtisch schon."
                confirm.informativeText = "Möchtest du die bestehende Datei ersetzen?"
                confirm.addButton(withTitle: "Ersetzen")
                confirm.addButton(withTitle: "Anderer Name")
                if confirm.runModal() != .alertFirstButtonReturn { continue }
            }
            return url
        }
    }

    // MARK: Schliessen

    /// Fragt bei ungespeicherten Änderungen nach. true = Fenster darf zu.
    func confirmDiscardOrSave() -> Bool {
        guard isDirty else { return true }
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

    func windowShouldClose(_ sender: NSWindow) -> Bool { confirmDiscardOrSave() }
    func windowWillClose(_ notification: Notification) { onClose?(self) }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var editors: [EditorController] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    // Beim Start ohne Dateien: automatisch ein leeres Fenster
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }
    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        newDocument(nil)
        return true
    }

    // Klick aufs Dock-Icon, während die App läuft
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if let w = editors.last?.window {
                if w.isMiniaturized { w.deminiaturize(nil) }
                w.makeKeyAndOrderFront(nil)
            } else {
                newDocument(nil)
            }
        }
        return false
    }

    // App bleibt im Dock aktiv, auch wenn alle Fenster zu sind (wie TextEdit)
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        for editor in editors where editor.isDirty {
            if !editor.confirmDiscardOrSave() { return .terminateCancel }
        }
        return .terminateNow
    }

    // Dateien aufs Dock-Icon ziehen oder per „Öffnen mit“
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(openFile)
    }

    // MARK: Aktionen

    @objc func showSettings(_ sender: Any?) {
        SettingsController.shared.showWindow(nil)
        SettingsController.shared.window?.makeKeyAndOrderFront(nil)
    }

    @objc func biggerFont(_ sender: Any?) { changeFontSize(by: 1) }
    @objc func smallerFont(_ sender: Any?) { changeFontSize(by: -1) }

    private func changeFontSize(by delta: Double) {
        var t = ThemeManager.shared.theme
        t.fontSize = min(36, max(9, t.fontSize + delta))
        t.name = "Eigenes"
        ThemeManager.shared.theme = t
    }

    @objc func choosePreset(_ sender: NSMenuItem) {
        guard ThemeManager.presets.indices.contains(sender.tag) else { return }
        ThemeManager.shared.theme = ThemeManager.presets[sender.tag]
    }

    @objc func newDocument(_ sender: Any?) {
        makeEditor().showWindow(nil)
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = desktopURL
        if panel.runModal() == .OK { panel.urls.forEach(openFile) }
    }

    private func openFile(_ url: URL) {
        if let existing = editors.first(where: { $0.fileURL?.standardizedFileURL == url.standardizedFileURL }) {
            existing.showWindow(nil)
            return
        }
        let text: String
        do {
            text = try EditorController.readText(from: url)
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "„\(url.lastPathComponent)“ konnte nicht geöffnet werden."
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return
        }
        // Ein leeres, unberührtes Fenster wird wiederverwendet
        let editor = editors.first(where: { $0.isEmptyAndUntouched }) ?? makeEditor()
        editor.setContent(text, url: url)
        editor.showWindow(nil)
    }

    private func makeEditor() -> EditorController {
        let editor = EditorController()
        if let last = editors.last?.window {
            editor.window?.setFrameTopLeftPoint(NSPoint(x: last.frame.minX + 24, y: last.frame.maxY - 24))
        } else {
            editor.window?.center()
        }
        editor.onClose = { [weak self] closed in
            self?.editors.removeAll { $0 === closed }
        }
        editors.append(editor)
        return editor
    }

    // MARK: Menü

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        func item(_ title: String, _ action: Selector?, _ key: String = "",
                  _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            return i
        }
        @discardableResult
        func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let m = NSMenu(title: title)
            items.forEach { m.addItem($0) }
            let holder = NSMenuItem()
            holder.submenu = m
            main.addItem(holder)
            return m
        }

        menu(appName, [
            item("Über \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Einstellungen …", #selector(AppDelegate.showSettings(_:)), ","),
            .separator(),
            item("\(appName) ausblenden", #selector(NSApplication.hide(_:)), "h"),
            item("Andere ausblenden", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Alle einblenden", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("\(appName) beenden", #selector(NSApplication.terminate(_:)), "q"),
        ])

        menu("Ablage", [
            item("Neu", #selector(AppDelegate.newDocument(_:)), "n"),
            item("Öffnen …", #selector(AppDelegate.openDocument(_:)), "o"),
            .separator(),
            item("Schliessen", #selector(NSWindow.performClose(_:)), "w"),
            item("Speichern", #selector(EditorController.saveDocument(_:)), "s"),
            item("Speichern unter …", #selector(EditorController.saveDocumentAs(_:)), "s", [.command, .shift]),
        ])

        let find = item("Suchen …", #selector(NSTextView.performFindPanelAction(_:)), "f")
        find.tag = NSTextFinder.Action.showFindInterface.rawValue
        menu("Bearbeiten", [
            item("Widerrufen", Selector(("undo:")), "z"),
            item("Wiederholen", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Ausschneiden", #selector(NSText.cut(_:)), "x"),
            item("Kopieren", #selector(NSText.copy(_:)), "c"),
            item("Einsetzen", #selector(NSText.paste(_:)), "v"),
            item("Alles auswählen", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Link einfügen …", #selector(EditorController.insertLink(_:)), "k"),
            find,
        ])

        var viewItems: [NSMenuItem] = [
            item("Schrift grösser", #selector(AppDelegate.biggerFont(_:)), "+"),
            item("Schrift kleiner", #selector(AppDelegate.smallerFont(_:)), "-"),
            .separator(),
        ]
        for (i, preset) in ThemeManager.presets.enumerated() {
            let p = item(preset.name, #selector(AppDelegate.choosePreset(_:)),
                         i < 9 ? "\(i + 1)" : "", [.command, .option])
            p.tag = i
            viewItems.append(p)
        }
        viewItems.append(.separator())
        viewItems.append(item("Einstellungen …", #selector(AppDelegate.showSettings(_:))))
        menu("Darstellung", viewItems)

        let windowMenu = menu("Fenster", [
            item("Im Dock ablegen", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoomen", #selector(NSWindow.performZoom(_:))),
        ])
        NSApp.windowsMenu = windowMenu

        return main
    }
}

// MARK: - Start

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
