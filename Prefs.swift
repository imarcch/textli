import Cocoa

// MARK: - Konstanten

let appName = "Textli"

let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]

/// ~/Library/Application Support/Textli
let supportURL: URL = {
    let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Textli", isDirectory: true)
    try? FileManager.default.createDirectory(at: url.appendingPathComponent("Drafts", isDirectory: true),
                                             withIntermediateDirectories: true)
    return url
}()

/// Entwürfe von noch nie gespeicherten Notizen (Absturzschutz)
let draftsURL = supportURL.appendingPathComponent("Drafts", isDirectory: true)

extension Notification.Name {
    static let prefsChanged = Notification.Name("TextliPrefsChanged")
    static let filesChanged = Notification.Name("TextliFilesChanged")
}

func showInfo(_ title: String, _ text: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = text
    alert.runModal()
}

// MARK: - Allgemeine Einstellungen

enum Prefs {
    private static let d = UserDefaults.standard

    private static func bool(_ key: String, _ fallback: Bool) -> Bool {
        d.object(forKey: key) as? Bool ?? fallback
    }
    private static func store(_ value: Any?, _ key: String) {
        d.set(value, forKey: key)
        NotificationCenter.default.post(name: .prefsChanged, object: nil)
    }

    /// Ordner für neue Dateien und für die Seitenleiste
    static var saveFolder: URL {
        get {
            if let path = d.string(forKey: "saveFolder") {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                    return URL(fileURLWithPath: path, isDirectory: true)
                }
            }
            return desktopURL
        }
        set { store(newValue.path, "saveFolder") }
    }

    static var autosave: Bool { get { bool("autosave", true) } set { store(newValue, "autosave") } }
    static var showStatusBar: Bool { get { bool("showStatusBar", true) } set { store(newValue, "showStatusBar") } }
    static var showSidebar: Bool { get { bool("showSidebar", false) } set { store(newValue, "showSidebar") } }
    static var menuBarNote: Bool { get { bool("menuBarNote", false) } set { store(newValue, "menuBarNote") } }
}

// MARK: - Zuletzt geöffnet

enum Recents {
    private static let key = "recents"

    static var urls: [URL] {
        (UserDefaults.standard.stringArray(forKey: key) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func add(_ url: URL) {
        var paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        paths.removeAll { $0 == url.path }
        paths.insert(url.path, at: 0)
        UserDefaults.standard.set(Array(paths.prefix(12)), forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - Mini-Notiz in der Menüleiste

final class MenuBarNote: NSObject, NSTextViewDelegate {
    private var item: NSStatusItem?
    private let popover = NSPopover()
    private var textView: NSTextView?
    private var fileURL: URL { supportURL.appendingPathComponent("Mini-Notiz.txt") }

    func setEnabled(_ on: Bool) {
        if on, item == nil {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            i.button?.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "Textli Mini-Notiz")
            i.button?.target = self
            i.button?.action = #selector(toggle(_:))
            item = i
            setupPopover()
        } else if !on, let i = item {
            popover.performClose(nil)
            NSStatusBar.system.removeStatusItem(i)
            item = nil
        }
    }

    private func setupPopover() {
        guard textView == nil else { return }
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 340, height: 280)
        let tv = scroll.documentView as! NSTextView
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.textContainerInset = NSSize(width: 8, height: 8)
        tv.delegate = self
        textView = tv

        let vc = NSViewController()
        vc.view = scroll
        popover.contentViewController = vc
        popover.contentSize = scroll.frame.size
        popover.behavior = .transient
    }

    @objc private func toggle(_ sender: Any?) {
        guard let button = item?.button, let tv = textView else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        tv.string = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        let font = ThemeManager.shared.theme.nsFont
        tv.font = NSFont(descriptor: font.fontDescriptor, size: 13) ?? .systemFont(ofSize: 13)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeFirstResponder(tv)
    }

    func textDidChange(_ notification: Notification) {
        guard let text = textView?.string else { return }
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
