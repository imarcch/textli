import Cocoa
import UniformTypeIdentifiers

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    static var shared: AppDelegate { NSApp.delegate as! AppDelegate }

    private(set) var editors: [EditorController] = []
    private(set) var isTerminating = false

    private let menuBarNote = MenuBarNote()
    private let recentMenu = NSMenu(title: "Zuletzt geöffnet")
    private let themeMenu = NSMenu(title: "Vorlage")

    // MARK: Start

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        restoreSession()
        // Falls nichts wiederhergestellt oder geöffnet wurde: leeres Fenster
        DispatchQueue.main.async {
            if self.editors.isEmpty { self.newDocument(nil) }
        }

        applyGlobalPrefs()
        NotificationCenter.default.addObserver(self, selector: #selector(applyGlobalPrefs),
                                               name: .prefsChanged, object: nil)

        if Prefs.checkUpdates,
           Date().timeIntervalSince(Prefs.lastUpdateCheck ?? .distantPast) > 24 * 60 * 60 {
            Updater.check(manual: false)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    // Das leere Fenster beim Start öffnen wir selbst (nach dem Wiederherstellen)
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }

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
        for editor in editors where editor.fileURL != nil && editor.isDirty {
            if Prefs.autosave {
                if !editor.save() { return .terminateCancel }
            } else if !editor.confirmDiscardOrSave() {
                return .terminateCancel
            }
        }
        // Ungespeicherte Notizen bleiben als Entwurf erhalten und kommen beim nächsten Start wieder
        isTerminating = true
        saveSession()
        return .terminateNow
    }

    @objc private func applyGlobalPrefs() {
        menuBarNote.setEnabled(Prefs.menuBarNote)
    }

    // MARK: Sitzung (offene Fenster) sichern & wiederherstellen

    func saveSession() {
        var entries: [[String: String]] = []
        var groups: [ObjectIdentifier: Int] = [:]
        for editor in editors {
            var entry: [String: String] = [:]
            if let group = editor.window?.tabGroup {
                let key = ObjectIdentifier(group)
                let number = groups[key] ?? groups.count
                groups[key] = number
                entry["group"] = String(number)
            }
            if let url = editor.fileURL {
                entry["path"] = url.path
            } else {
                editor.writeDraft()
                guard let id = editor.draftID else { continue }
                entry["draft"] = id
            }
            if let frame = editor.window?.frame { entry["frame"] = NSStringFromRect(frame) }
            entries.append(entry)
        }
        UserDefaults.standard.set(entries, forKey: "session")
    }

    private func restoreSession() {
        let entries = UserDefaults.standard.array(forKey: "session") as? [[String: String]] ?? []
        var usedDrafts = Set<String>()
        var lastInGroup: [String: NSWindow] = [:]   // Tabs wieder zusammenfügen

        func present(_ editor: EditorController, _ entry: [String: String]) {
            guard let w = editor.window else { return }
            if let group = entry["group"], let host = lastInGroup[group] {
                host.addTabbedWindow(w, ordered: .above)
            } else {
                restoreFrame(editor, entry)
                editor.showWindow(nil)
            }
            if let group = entry["group"] { lastInGroup[group] = w }
        }

        for entry in entries {
            if let path = entry["path"] {
                let url = URL(fileURLWithPath: path)
                if editors.contains(where: { $0.fileURL?.standardizedFileURL == url.standardizedFileURL }) { continue }
                guard let text = try? EditorController.readText(from: url) else { continue }
                let editor = makeEditor()
                editor.setContent(text, url: url)
                present(editor, entry)
            } else if let id = entry["draft"], let editor = restoreDraft(id: id) {
                usedDrafts.insert(id)
                present(editor, entry)
            }
        }

        // Entwürfe, die in keiner Sitzung stehen (z. B. nach einem Absturz), ebenfalls öffnen
        let files = (try? FileManager.default.contentsOfDirectory(at: draftsURL, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "txt" {
            let id = file.deletingPathExtension().lastPathComponent
            if !usedDrafts.contains(id), let editor = restoreDraft(id: id) { showAsTab(editor) }
        }
    }

    /// Lädt einen Entwurf in ein neues (noch nicht angezeigtes) Editor-Fenster
    private func restoreDraft(id: String) -> EditorController? {
        let url = draftsURL.appendingPathComponent(id + ".txt")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        if text.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        let editor = makeEditor()
        editor.loadDraft(text, id: id)
        return editor
    }

    private func restoreFrame(_ editor: EditorController, _ entry: [String: String]) {
        guard let s = entry["frame"] else { return }
        let rect = NSRectFromString(s)
        if rect.width > 100 && rect.height > 100 { editor.window?.setFrame(rect, display: false) }
    }

    // MARK: Dateien öffnen

    // Dateien aufs Dock-Icon ziehen oder per „Öffnen mit“
    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { openFile($0) }
    }

    /// ⌘N: neues, eigenes Fenster
    @objc func newDocument(_ sender: Any?) {
        makeEditor().showWindow(nil)
    }

    /// ⌘T: Schnellnotiz als neuer Tab im aktuellen Fenster
    @objc func newTab(_ sender: Any?) {
        showAsTab(makeEditor())
    }

    // „+“ in der Tableiste
    @objc func newWindowForTab(_ sender: Any?) {
        newTab(sender)
    }

    /// Zeigt einen Editor als Tab im vordersten Textli-Fenster (oder als eigenes Fenster, falls keins offen ist)
    private func showAsTab(_ editor: EditorController) {
        guard let w = editor.window else { return }
        let candidates = [NSApp.keyWindow, NSApp.mainWindow] + editors.reversed().map { $0.window }
        let host = candidates.compactMap { $0 }.first { candidate in
            candidate !== w && candidate.isVisible && editors.contains { $0.window === candidate }
        }
        if let host {
            host.addTabbedWindow(w, ordered: .above)
            w.makeKeyAndOrderFront(nil)
        } else {
            editor.showWindow(nil)
        }
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = Prefs.saveFolder
        if panel.runModal() == .OK { panel.urls.forEach { openFile($0) } }
    }

    func openFile(_ url: URL, preferredEditor: EditorController? = nil) {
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

        // Aus der Seitenleiste: im gleichen Fenster öffnen, wenn dort nichts Ungesichertes ist
        var target: EditorController?
        if let p = preferredEditor {
            if p.fileURL != nil && p.isDirty && Prefs.autosave { p.save() }
            if p.isEmptyAndUntouched || (p.fileURL != nil && !p.isDirty) { target = p }
        }
        if target == nil { target = editors.first(where: { $0.isEmptyAndUntouched }) }
        let editor: EditorController
        if let target {
            editor = target
            editor.setContent(text, url: url)
            editor.showWindow(nil)
        } else {
            editor = makeEditor()
            editor.setContent(text, url: url)
            showAsTab(editor)
        }
        Recents.add(url)
        saveSession()
    }

    @objc func openRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        openFile(url)
    }

    @objc func clearRecents(_ sender: Any?) {
        Recents.clear()
    }

    private func makeEditor() -> EditorController {
        let editor = EditorController()
        if let last = editors.last?.window {
            editor.window?.setFrame(last.frame, display: false)
            editor.window?.setFrameTopLeftPoint(NSPoint(x: last.frame.minX + 24, y: last.frame.maxY - 24))
        } else {
            editor.window?.center()
        }
        editor.onClose = { [weak self] closed in
            guard let self else { return }
            self.editors.removeAll { $0 === closed }
            if !self.isTerminating { self.saveSession() }
        }
        editors.append(editor)
        return editor
    }

    // MARK: Darstellung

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

    @objc func chooseTheme(_ sender: NSMenuItem) {
        let all = ThemeManager.shared.allThemes
        guard all.indices.contains(sender.tag) else { return }
        ThemeManager.shared.theme = all[sender.tag]
    }

    @objc func toggleSidebar(_ sender: Any?) { Prefs.showSidebar.toggle() }
    @objc func toggleStatusBar(_ sender: Any?) { Prefs.showStatusBar.toggle() }
    @objc func checkForUpdates(_ sender: Any?) { Updater.check(manual: true) }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleSidebar(_:)):   menuItem.state = Prefs.showSidebar ? .on : .off
        case #selector(toggleStatusBar(_:)): menuItem.state = Prefs.showStatusBar ? .on : .off
        case #selector(chooseTheme(_:)):
            let all = ThemeManager.shared.allThemes
            let current = ThemeManager.shared.theme
            menuItem.state = all.indices.contains(menuItem.tag) && all[menuItem.tag].looksLike(current) ? .on : .off
        default: break
        }
        return true
    }

    // MARK: Dynamische Menüs

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === recentMenu {
            menu.removeAllItems()
            let urls = Recents.urls
            if urls.isEmpty {
                let empty = NSMenuItem(title: "Keine Einträge", action: nil, keyEquivalent: "")
                empty.isEnabled = false
                menu.addItem(empty)
            }
            for url in urls { menu.addItem(recentItem(url)) }
            menu.addItem(.separator())
            menu.addItem(NSMenuItem(title: "Liste löschen", action: #selector(clearRecents(_:)), keyEquivalent: ""))
        }
    }

    /// Vorlagen-Menü neu aufbauen (beim Start und wenn sich Vorlagen ändern), damit ⌥⌘1 … ⌥⌘9 immer funktionieren
    @objc private func rebuildThemeMenu() {
        themeMenu.removeAllItems()
        for (i, theme) in ThemeManager.shared.allThemes.enumerated() {
            if i == ThemeManager.presets.count { themeMenu.addItem(.separator()) }
            let item = NSMenuItem(title: theme.name, action: #selector(chooseTheme(_:)),
                                  keyEquivalent: i < 9 ? "\(i + 1)" : "")
            item.keyEquivalentModifierMask = [.command, .option]
            item.tag = i
            themeMenu.addItem(item)
        }
    }

    private func recentItem(_ url: URL) -> NSMenuItem {
        let item = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
        item.representedObject = url
        item.target = self
        item.image = NSWorkspace.shared.icon(forFile: url.path)
        item.image?.size = NSSize(width: 16, height: 16)
        return item
    }

    // Rechtsklick aufs Dock-Icon
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let new = NSMenuItem(title: "Neue Notiz", action: #selector(newTab(_:)), keyEquivalent: "")
        new.target = self
        menu.addItem(new)
        let recents = Recents.urls.prefix(6)
        if !recents.isEmpty {
            menu.addItem(.separator())
            for url in recents { menu.addItem(recentItem(url)) }
        }
        return menu
    }

    // MARK: Hauptmenü

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        func item(_ title: String, _ action: Selector?, _ key: String = "",
                  _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            return i
        }
        func findItem(_ title: String, _ key: String, _ mods: NSEvent.ModifierFlags, _ action: NSTextFinder.Action) -> NSMenuItem {
            let i = item(title, #selector(NSTextView.performFindPanelAction(_:)), key, mods)
            i.tag = action.rawValue
            return i
        }
        func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            i.submenu = menu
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
        let up = String(Character(UnicodeScalar(UInt16(NSUpArrowFunctionKey))!))
        let down = String(Character(UnicodeScalar(UInt16(NSDownArrowFunctionKey))!))

        recentMenu.delegate = self
        rebuildThemeMenu()
        NotificationCenter.default.addObserver(self, selector: #selector(rebuildThemeMenu),
                                               name: ThemeManager.didChange, object: nil)

        menu(appName, [
            item("Über \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Einstellungen …", #selector(showSettings(_:)), ","),
            item("Nach Updates suchen …", #selector(checkForUpdates(_:))),
            .separator(),
            item("\(appName) ausblenden", #selector(NSApplication.hide(_:)), "h"),
            item("Andere ausblenden", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Alle einblenden", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("\(appName) beenden", #selector(NSApplication.terminate(_:)), "q"),
        ])

        menu("Ablage", [
            item("Neuer Tab", #selector(newTab(_:)), "t"),
            item("Neues Fenster", #selector(newDocument(_:)), "n"),
            item("Öffnen …", #selector(openDocument(_:)), "o"),
            submenu("Zuletzt geöffnet", recentMenu),
            .separator(),
            item("Schliessen", #selector(NSWindow.performClose(_:)), "w"),
            item("Speichern", #selector(EditorController.saveDocument(_:)), "s"),
            item("Speichern unter …", #selector(EditorController.saveDocumentAs(_:)), "s", [.command, .shift]),
            .separator(),
            item("Als PDF exportieren …", #selector(EditorController.exportPDF(_:))),
            item("Drucken …", #selector(EditorController.printText(_:)), "p"),
        ])

        menu("Bearbeiten", [
            item("Widerrufen", Selector(("undo:")), "z"),
            item("Wiederholen", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Ausschneiden", #selector(NSText.cut(_:)), "x"),
            item("Kopieren", #selector(NSText.copy(_:)), "c"),
            item("Einsetzen", #selector(NSText.paste(_:)), "v"),
            item("Alles auswählen", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Zeile nach oben", #selector(EditorController.moveLineUp(_:)), up, .option),
            item("Zeile nach unten", #selector(EditorController.moveLineDown(_:)), down, .option),
            item("Zeile duplizieren", #selector(EditorController.duplicateLine(_:)), "d", [.command, .shift]),
            .separator(),
            item("Link einfügen …", #selector(EditorController.insertLink(_:)), "k"),
            .separator(),
            findItem("Suchen …", "f", .command, .showFindInterface),
            findItem("Suchen und ersetzen …", "f", [.command, .option], .showReplaceInterface),
            findItem("Weitersuchen", "g", .command, .nextMatch),
            findItem("Vorheriges suchen", "g", [.command, .shift], .previousMatch),
        ])

        menu("Darstellung", [
            item("Seitenleiste", #selector(toggleSidebar(_:)), "s", [.command, .control]),
            item("Statusleiste", #selector(toggleStatusBar(_:)), "/", .command),
            item("Fokus-Modus", #selector(EditorController.toggleFocusMode(_:)), "f", [.command, .shift]),
            .separator(),
            item("Schrift grösser", #selector(biggerFont(_:)), "+"),
            item("Schrift kleiner", #selector(smallerFont(_:)), "-"),
            .separator(),
            submenu("Vorlage", themeMenu),
            item("Einstellungen …", #selector(showSettings(_:))),
        ])

        let windowMenu = menu("Fenster", [
            item("Im Dock ablegen", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoomen", #selector(NSWindow.performZoom(_:))),
            item("Immer im Vordergrund", #selector(EditorController.toggleFloating(_:)), "t", [.command, .option]),
            .separator(),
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
