import Cocoa

// MARK: - Einstellungsfenster (⌘,)

final class SettingsController: NSWindowController {
    static let shared = SettingsController()

    private let presetPopup = NSPopUpButton()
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
    private var updating = false

    private init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 460),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Einstellungen"
        w.isReleasedWhenClosed = false
        super.init(window: w)
        buildUI()
        refreshControls()
        w.center()
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged),
                                               name: ThemeManager.didChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func themeChanged() { refreshControls() }

    // MARK: Aufbau

    private func buildUI() {
        presetPopup.removeAllItems()
        ThemeManager.presets.forEach { presetPopup.addItem(withTitle: $0.name) }
        presetPopup.addItem(withTitle: "Eigenes")
        presetPopup.target = self
        presetPopup.action = #selector(presetChanged)

        for well in [bgWell, textWell, accentWell] {
            well.target = self
            well.action = #selector(controlChanged)
            well.translatesAutoresizingMaskIntoConstraints = false
            well.widthAnchor.constraint(equalToConstant: 56).isActive = true
            well.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }

        // Schriften: drei System-Schriften zuerst, dann alle installierten Familien
        fontPopup.removeAllItems()
        let menu = fontPopup.menu!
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
            if let f = NSFont(name: family, size: 13) ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 13) {
                i.attributedTitle = NSAttributedString(string: family, attributes: [.font: f])
            }
            menu.addItem(i)
        }
        fontPopup.target = self
        fontPopup.action = #selector(controlChanged)

        for s in [sizeSlider, lineSlider, padSlider, opacitySlider] {
            s.isContinuous = true
            s.target = self
            s.action = #selector(controlChanged)
            s.translatesAutoresizingMaskIntoConstraints = false
            s.widthAnchor.constraint(equalToConstant: 220).isActive = true
        }
        for l in [sizeLabel, lineLabel, padLabel, opacityLabel] {
            l.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            l.translatesAutoresizingMaskIntoConstraints = false
            l.widthAnchor.constraint(equalToConstant: 60).isActive = true
        }
        blurCheck.target = self
        blurCheck.action = #selector(controlChanged)

        let reset = NSButton(title: "Auf „Hell“ zurücksetzen", target: self, action: #selector(resetTheme))

        func label(_ s: String) -> NSTextField { NSTextField(labelWithString: s) }
        func row(_ views: NSView...) -> NSStackView {
            let st = NSStackView(views: views)
            st.orientation = .horizontal
            st.spacing = 8
            return st
        }
        func hint(_ s: String) -> NSTextField {
            let l = NSTextField(labelWithString: s)
            l.textColor = .secondaryLabelColor
            l.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            return l
        }

        let grid = NSGridView(views: [
            [label("Vorlage:"), presetPopup],
            [label("Hintergrund:"), bgWell],
            [label("Text:"), textWell],
            [label("Akzent:"), row(accentWell, hint("Cursor, Auswahl und Links"))],
            [label("Schrift:"), fontPopup],
            [label("Grösse:"), row(sizeSlider, sizeLabel)],
            [label("Zeilenabstand:"), row(lineSlider, lineLabel)],
            [label("Rand:"), row(padSlider, padLabel)],
            [label("Deckkraft:"), row(opacitySlider, opacityLabel)],
            [NSGridCell.emptyContentView, blurCheck],
            [NSGridCell.emptyContentView, hint("Milchglas wirkt, wenn die Deckkraft unter 100 % liegt.")],
            [NSGridCell.emptyContentView, reset],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .none
        for i in 0..<grid.numberOfRows { grid.row(at: i).yPlacement = .center }
        grid.columnSpacing = 12
        grid.rowSpacing = 12
        grid.row(at: 1).topPadding = 8
        grid.row(at: 4).topPadding = 8
        grid.row(at: 8).topPadding = 8
        grid.row(at: 11).topPadding = 8
        grid.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
        ])
        window?.contentView = content
        window?.setContentSize(content.fittingSize)
    }

    // MARK: Werte ↔ Bedienelemente

    private func refreshControls() {
        updating = true
        defer { updating = false }
        let t = ThemeManager.shared.theme

        if let i = ThemeManager.presets.firstIndex(where: { $0.looksLike(t) }) {
            presetPopup.selectItem(at: i)
        } else {
            presetPopup.selectItem(at: ThemeManager.presets.count)
        }
        // Farbfelder nur setzen, wenn sich wirklich etwas geändert hat (sonst Rückkopplung mit dem Farbfenster)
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
    }

    @objc private func controlChanged(_ sender: Any?) {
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
        refreshControls()
    }

    @objc private func presetChanged(_ sender: Any?) {
        let i = presetPopup.indexOfSelectedItem
        guard i >= 0, i < ThemeManager.presets.count else { return }
        ThemeManager.shared.theme = ThemeManager.presets[i]
        refreshControls()
    }

    @objc private func resetTheme(_ sender: Any?) {
        ThemeManager.shared.theme = ThemeManager.presets[0]
        refreshControls()
    }
}
