import Cocoa

// MARK: - Theme (wird als JSON in den Einstellungen gespeichert)

struct Theme: Codable, Equatable {
    var name: String
    var background: String   // Hex, z. B. "#FFFFFF"
    var text: String
    var accent: String       // Cursor, Auswahl, Links
    var font: String         // "system-mono" | "system" | "system-serif" | Name einer Schriftfamilie
    var fontSize: Double
    var lineHeight: Double   // 1.0 … 2.0
    var padding: Double      // Rand in Punkten
    var opacity: Double      // 0.3 … 1.0
    var blur: Bool           // Milchglas

    var backgroundColor: NSColor { NSColor(hex: background) ?? .textBackgroundColor }
    var textColor: NSColor { NSColor(hex: text) ?? .textColor }
    var accentColor: NSColor { NSColor(hex: accent) ?? .controlAccentColor }

    var nsFont: NSFont {
        let size = CGFloat(fontSize)
        switch font {
        case "system-mono":
            return .monospacedSystemFont(ofSize: size, weight: .regular)
        case "system":
            return .systemFont(ofSize: size)
        case "system-serif":
            if let d = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif),
               let f = NSFont(descriptor: d, size: size) { return f }
            return .systemFont(ofSize: size)
        default:
            return NSFontManager.shared.font(withFamily: font, traits: [], weight: 5, size: size)
                ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        }
    }

    /// Gleiches Aussehen (Name wird ignoriert)
    func looksLike(_ other: Theme) -> Bool {
        var a = self; a.name = ""
        var b = other; b.name = ""
        return a == b
    }
}

// MARK: - Vorlagen & Speicherung

final class ThemeManager {
    static let shared = ThemeManager()
    static let didChange = Notification.Name("TextliThemeDidChange")
    private let key = "theme"

    static let presets: [Theme] = [
        Theme(name: "Hell", background: "#FFFFFF", text: "#1D1D1F", accent: "#007AFF",
              font: "system-mono", fontSize: 14, lineHeight: 1.2, padding: 16, opacity: 1, blur: false),
        Theme(name: "Dunkel", background: "#1E1E1E", text: "#E6E6E6", accent: "#64D2FF",
              font: "system-mono", fontSize: 14, lineHeight: 1.2, padding: 16, opacity: 1, blur: false),
        Theme(name: "Papier", background: "#F7F1E3", text: "#3B3024", accent: "#B5651D",
              font: "system-serif", fontSize: 16, lineHeight: 1.45, padding: 36, opacity: 1, blur: false),
        Theme(name: "Textli-Grün", background: "#32A88B", text: "#F6F0DC", accent: "#FFFFFF",
              font: "system-serif", fontSize: 16, lineHeight: 1.4, padding: 28, opacity: 1, blur: false),
        Theme(name: "Nacht", background: "#0F172A", text: "#CBD5E1", accent: "#F59E0B",
              font: "system-mono", fontSize: 14, lineHeight: 1.3, padding: 20, opacity: 1, blur: false),
        Theme(name: "Milchglas", background: "#1E1E1E", text: "#F0F0F0", accent: "#64D2FF",
              font: "system", fontSize: 15, lineHeight: 1.3, padding: 20, opacity: 0.55, blur: true),
    ]

    private let customKey = "customThemes"

    var theme: Theme {
        didSet {
            guard theme != oldValue else { return }
            if let data = try? JSONEncoder().encode(theme) { UserDefaults.standard.set(data, forKey: key) }
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }

    /// Vom Benutzer gespeicherte Vorlagen
    var customThemes: [Theme] {
        didSet {
            if let data = try? JSONEncoder().encode(customThemes) { UserDefaults.standard.set(data, forKey: customKey) }
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }

    var allThemes: [Theme] { Self.presets + customThemes }

    /// Eigene Vorlage, die genau wie das aktuelle Theme aussieht (falls vorhanden)
    var matchingCustomTheme: Theme? { customThemes.first { $0.looksLike(theme) } }

    func saveCurrent(as name: String) {
        var t = theme
        t.name = name
        customThemes.removeAll { $0.name == name }
        customThemes.append(t)
        theme = t
    }

    func deleteCustom(named name: String) {
        customThemes.removeAll { $0.name == name }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Theme.self, from: data) {
            theme = saved
        } else {
            theme = Self.presets[0]
        }
        if let data = UserDefaults.standard.data(forKey: customKey),
           let saved = try? JSONDecoder().decode([Theme].self, from: data) {
            customThemes = saved
        } else {
            customThemes = []
        }
    }
}

// MARK: - Farb-Helfer

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        let r = Int((c.redComponent * 255).rounded())
        let g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    var isDark: Bool {
        let c = usingColorSpace(.sRGB) ?? self
        return 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent < 0.5
    }
}
