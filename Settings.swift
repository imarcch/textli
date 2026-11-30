import Cocoa

// MARK: - Einstellungsfenster (⌘,)

final class SettingsController: NSWindowController {
    static let shared = SettingsController()

    // Darstellung
    private let presetPopup = NSPopUpButton()
    private let saveThemeButton = NSButton()
    private let deleteThemeButton = NSButton()
    private let bgWell = NSColorWell()
    private let textWell = NSColorWell()
    private let accentWell = NSColorWell()
    private let fontPopup = NSPopUpButton()
    private let sizeSlider = NSSlider(value: 14, minValue: 9, maxValue: 36, target: nil, action: nil)
    private let lineSlider = NSSlider(value: 1.2, minValue: 1.0, maxValue: 2.0, target: nil, action: nil)
    private let padSlider = NSSlider(value: 16, minValue: 0, maxValue: 80, target: nil, action: nil)
    private let opacitySlider = NSSlider(value: 1, minValue: 0.3, maxValue: 1.0, target: nil, action: nil)
    private let sizeLabel = NSTextField(labelWithString: "")
    private let lineLabel = NSTextField(labelWithString: "")
    private let padLabel = NSTextField(labelWithString: "")
    private let opacityLabel = NSTextField(labelWithString: "")
    private let blurCheck = NSButton(checkboxWithTitle: "Milchglas (Hintergrund verschwommen)", target: nil, action: nil)

    // Allgemein
    private let folderLabel = NSTextField(labelWithString: "")
    private let autosaveCheck = NSButton(checkboxWithTitle: "Gespeicherte Dateien automatisch sichern", target: nil, action: nil)
    private let tabsCheck = NSButton(checkboxWithTitle: "Neue Notizen als Tabs öffnen", target: nil, action: nil)
    private let hotKeyCheck = NSButton(checkboxWithTitle: "Schnellnotiz mit ⌃⌥N (auch aus anderen Apps)", target: nil, action: nil)
    private let menuBarCheck = NSButton(checkboxWithTitle: "Mini-Notiz in der Menüleiste", target: nil, action: nil)
    private let updatesCheck = NSButton(checkboxWithTitle: "Täglich nach Updates suchen", target: nil, action: nil)

    private var updating = false

    private init() {
        super.init(window: nil)

        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(makeTab("Darstellung", symbol: "paintpalette", view: buildAppearanceView()))
        tabs.addTabViewItem(makeTab("Allgemein", symbol: "gearshape", view: buildGeneralView()))

        let w = NSWindow(contentViewController: tabs)
        w.styleMask = [.titled, .closable]
        w.toolbarStyle = .preference
        w.isReleasedWhenClosed = false
        window = w

        refreshControls()
        w.center()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(refreshControls), name: ThemeManager.didChange, object: nil)
        nc.addObserver(self, selector: #selector(refreshControls), name: .prefsChanged, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func makeTab(_ title: String, symbol: String, view: NSView) -> NSTabViewItem {
        let vc = NSViewController()
        vc.view = view
        vc.title = title
        vc.preferredContentSize = view.fittingSize
        let item = NSTabViewItem(viewController: vc)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }

    // MARK: Hilfen für den Aufbau

    private func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }

    private func hint(_ s: String) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s)
        l.textColor = .secondaryLabelColor
        l.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        l.preferredMaxLayoutWidth = 320
        return l
    }

    private func row(_ views: NSView...) -> NSStackView {
        let st = NSStackView(views: views)
        st.orientation = .horizontal
        st.spacing = 8
        return st
    }

    private func wrap(_ grid: NSGridView) -> NSView {
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .none
        for i in 0..<grid.numberOfRows { grid.row(at: i).yPlacement = .center }
        grid.columnSpacing = 12
        grid.rowSpacing = 12
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 28),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -28),
        ])
        content.setFrameSize(content.fittingSize)
        return content
    }

    // MARK: Darstellung

    private func buildAppearanceView() -> NSView {
        presetPopup.target = self
        presetPopup.action = #selector(presetChanged)

        saveThemeButton.title = "Als Vorlage sichern …"
        saveThemeButton.bezelStyle = .rounded
        saveThemeButton.target = self
        saveThemeButton.action = #selector(saveTheme)
        deleteThemeButton.title = "Löschen"
        deleteThemeButton.bezelStyle = .rounded
        deleteThemeButton.target = self
        deleteThemeButton.action = #selector(deleteTheme)

        for well in [bgWell, textWell, accentWell] {
            well.target = self
            well.action = #selector(appearanceChanged)
            well.translatesAutoresizingMaskIntoConstraints = false
            well.widthAnchor.constraint(equalToConstant: 56).isActive = true
            well.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }

        // Schriften: drei System-Schriften zuerst, dann alle installierten Familien
        fontPopup.removeAllItems()
        if let menu = fontPopup.menu {
            for (title, token) in [("SF Mono (System, Monospace)", "system-mono"),
                                   ("SF Pro (System)", "system"),
                                   ("New York (System, Serifen)", "system-serif")] {
                let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                i.representedObject = token
                menu.addItem(i)
            }
            menu.addItem(.separator())
            for family in NSFontManager.shared.availableFontFamilies where !family.hasPrefix(".") {
                let i = NSMenuItem(title: family, action: nil, keyEquivalent: "")
                i.representedObject = family
                if let f = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 13) {
                    i.attributedTitle = NSAttributedString(string: family, attributes: [.font: f])
                }
                menu.addItem(i)
            }
        }
        fontPopup.target = self
        fontPopup.action = #selector(appearanceChanged)

        for s in [sizeSlider, lineSlider, padSlider, opacitySlider] {
            s.isContinuous = true
            s.target = self
            s.action = #selector(appearanceChanged)
            s.translatesAutoresizingMaskIntoConstraints = false
            s.widthAnchor.constraint(equalToConstant: 220).isActive = true
        }
        for l in [sizeLabel, lineLabel, padLabel, opacityLabel] {
            l.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            l.translatesAutoresizingMaskIntoConstraints = false
            l.widthAnchor.constraint(equalToConstant: 60).isActive = true
        }
        blurCheck.target = self
        blurCheck.action = #selector(appearanceChanged)

        let grid = NSGridView(views: [
            [label("Vorlage:"), row(presetPopup, saveThemeButton, deleteThemeButton)],
            [label("Hintergrund:"), bgWell],
            [label("Text:"), textWell],
            [label("Akzent:"), row(accentWell, hint("Cursor, Auswahl, Links und Checkboxen"))],
            [label("Schrift:"), fontPopup],
            [label("Grösse:"), row(sizeSlider, sizeLabel)],
            [label("Zeilenabstand:"), row(lineSlider, lineLabel)],
            [label("Rand:"), row(padSlider, padLabel)],
            [label("Deckkraft:"), row(opacitySlider, opacityLabel)],
            [NSGridCell.emptyContentView, blurCheck],
            [NSGridCell.emptyContentView, hint("Milchglas wirkt, wenn die Deckkraft unter 100 % liegt.")],
        ])
        grid.row(at: 1).topPadding = 8
        grid.row(at: 4).topPadding = 8
        grid.row(at: 8).topPadding = 8
        return wrap(grid)
    }

    // MARK: Allgemein

    private func buildGeneralView() -> NSView {
        folderLabel.lineBreakMode = .byTruncatingMiddle
        folderLabel.translatesAutoresizingMaskIntoConstraints = false
        folderLabel.widthAnchor.constraint(equalToConstant: 240).isActive = true
        let change = NSButton(title: "Ändern …", target: self, action: #selector(chooseFolder))
        let reveal = NSButton(title: "Im Finder zeigen", target: self, action: #selector(revealFolder))

        for check in [autosaveCheck, tabsCheck, hotKeyCheck, menuBarCheck, updatesCheck] {
            check.target = self
            check.action = #selector(generalChanged)
        }
        let checkNow = NSButton(title: "Jetzt prüfen", target: self, action: #selector(checkNow))

        let grid = NSGridView(views: [
            [label("Speicherort:"), folderLabel],
            [NSGridCell.emptyContentView, row(change, reveal)],
            [NSGridCell.emptyContentView, hint("Hier landen neue Notizen. Die Seitenleiste zeigt alle .txt-Dateien aus diesem Ordner.")],
            [label("Speichern:"), autosaveCheck],
            [NSGridCell.emptyContentView, hint("Ungespeicherte Notizen ohne Namen werden immer als Entwurf gesichert und kommen nach einem Neustart wieder.")],
            [label("Fenster:"), tabsCheck],
            [label("Schnellzugriff:"), hotKeyCheck],
            [NSGridCell.emptyContentView, menuBarCheck],
            [label("Updates:"), row(updatesCheck, checkNow)],
        ])
        grid.row(at: 3).topPadding = 8
        grid.row(at: 5).topPadding = 8
        grid.row(at: 6).topPadding = 8
        grid.row(at: 8).topPadding = 8
        return wrap(grid)
    }

    // MARK: Werte ↔ Bedienelemente

    @objc private func refreshControls() {
        updating = true
        defer { updating = false }
        let manager = ThemeManager.shared
        let t = manager.theme

        // Vorlagen-Liste (eingebaut + eigene)
        presetPopup.removeAllItems()
        if let menu = presetPopup.menu {
            for (i, theme) in manager.allThemes.enumerated() {
                if i == ThemeManager.presets.count { menu.addItem(.separator()) }
                let item = NSMenuItem(title: theme.name, action: nil, keyEquivalent: "")
                item.representedObject = i
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let own = NSMenuItem(title: "Eigenes", action: nil, keyEquivalent: "")
            own.representedObject = -1
            menu.addItem(own)
        }
        let matchIndex = manager.allThemes.firstIndex(where: { $0.looksLike(t) }) ?? -1
        if let item = presetPopup.itemArray.first(where: { ($0.representedObject as? Int) == matchIndex }) {
            presetPopup.select(item)
        }
        deleteThemeButton.isEnabled = manager.matchingCustomTheme != nil

        // Farbfelder nur setzen, wenn sich etwas geändert hat (sonst Rückkopplung mit dem Farbfenster)
        if bgWell.color.hexString != t.background { bgWell.color = t.backgroundColor }
        if textWell.color.hexString != t.text { textWell.color = t.textColor }
        if accentWell.color.hexString != t.accent { accentWell.color = t.accentColor }

        if let item = fontPopup.itemArray.first(where: { ($0.representedObject as? String) == t.font }) {
            fontPopup.select(item)
        } else {
            fontPopup.selectItem(at: 0)
        }
        sizeSlider.doubleValue = t.fontSize
        lineSlider.doubleValue = t.lineHeight
        padSlider.doubleValue = t.padding
        opacitySlider.doubleValue = t.opacity
        blurCheck.state = t.blur ? .on : .off
        sizeLabel.stringValue = "\(Int(t.fontSize)) pt"
        lineLabel.stringValue = String(format: "%.2f×", t.lineHeight)
        padLabel.stringValue = "\(Int(t.padding)) pt"
        opacityLabel.stringValue = "\(Int((t.opacity * 100).rounded())) %"

        // Allgemein
        folderLabel.stringValue = (Prefs.saveFolder.path as NSString).abbreviatingWithTildeInPath
        folderLabel.toolTip = Prefs.saveFolder.path
        autosaveCheck.state = Prefs.autosave ? .on : .off
        tabsCheck.state = Prefs.useTabs ? .on : .off
        hotKeyCheck.state = Prefs.quickNoteHotKey ? .on : .off
        menuBarCheck.state = Prefs.menuBarNote ? .on : .off
        updatesCheck.state = Prefs.checkUpdates ? .on : .off
    }

    @objc private func appearanceChanged(_ sender: Any?) {
        guard !updating else { return }
        var t = ThemeManager.shared.theme
        t.name = "Eigenes"
        t.background = bgWell.color.hexString
        t.text = textWell.color.hexString
        t.accent = accentWell.color.hexString
        t.font = fontPopup.selectedItem?.representedObject as? String ?? "system-mono"
        t.fontSize = sizeSlider.doubleValue.rounded()
        t.lineHeight = (lineSlider.doubleValue * 20).rounded() / 20
        t.padding = padSlider.doubleValue.rounded()
        t.opacity = (opacitySlider.doubleValue * 100).rounded() / 100
        t.blur = blurCheck.state == .on
        ThemeManager.shared.theme = t
    }

    @objc private func presetChanged(_ sender: Any?) {
        guard let index = presetPopup.selectedItem?.representedObject as? Int else { return }
        let all = ThemeManager.shared.allThemes
        if all.indices.contains(index) { ThemeManager.shared.theme = all[index] }
        refreshControls()
    }

    @objc private func saveTheme(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Aktuelles Aussehen als Vorlage sichern"
        alert.informativeText = "Wie soll die Vorlage heissen?"
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "z. B. Abends"
        field.stringValue = ThemeManager.shared.matchingCustomTheme?.name ?? ""
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        ThemeManager.shared.saveCurrent(as: name)
    }

    @objc private func deleteTheme(_ sender: Any?) {
        guard let custom = ThemeManager.shared.matchingCustomTheme else { return }
        ThemeManager.shared.deleteCustom(named: custom.name)
    }

    @objc private func generalChanged(_ sender: Any?) {
        guard !updating else { return }
        // Erst alle Werte lesen: jede Zuweisung löst ein Auffrischen der Bedienelemente aus
        let autosave = autosaveCheck.state == .on
        let tabs = tabsCheck.state == .on
        let hotKey = hotKeyCheck.state == .on
        let menuBar = menuBarCheck.state == .on
        let updates = updatesCheck.state == .on
        if Prefs.autosave != autosave { Prefs.autosave = autosave }
        if Prefs.useTabs != tabs { Prefs.useTabs = tabs }
        if Prefs.quickNoteHotKey != hotKey { Prefs.quickNoteHotKey = hotKey }
        if Prefs.menuBarNote != menuBar { Prefs.menuBarNote = menuBar }
        if Prefs.checkUpdates != updates { Prefs.checkUpdates = updates }
    }

    @objc private func chooseFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = Prefs.saveFolder
        panel.prompt = "Auswählen"
        panel.message = "Wo sollen neue Notizen gespeichert werden?"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Prefs.saveFolder = url
        NotificationCenter.default.post(name: .filesChanged, object: nil)
    }

    @objc private func revealFolder(_ sender: Any?) {
        NSWorkspace.shared.open(Prefs.saveFolder)
    }

    @objc private func checkNow(_ sender: Any?) {
        Updater.check(manual: true)
    }
}
