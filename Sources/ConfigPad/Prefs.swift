import AppKit

extension Notification.Name {
    static let netEditFontChanged = Notification.Name("NetEditFontChanged")
}

enum Prefs {
    private static let d = UserDefaults.standard

    static func register() {
        d.register(defaults: [
            "autoConvertMACs": true,
            "convertOnOpen": true,
            "uppercaseMACs": false,
            "wrapLines": false,
            "fontSize": 13.0,
        ])
    }

    /// Convert MACs to xx:xx:xx:xx:xx:xx as you type and paste.
    static var autoConvert: Bool {
        get { d.bool(forKey: "autoConvertMACs") }
        set { d.set(newValue, forKey: "autoConvertMACs") }
    }

    /// Convert MACs when a file is opened.
    static var convertOnOpen: Bool {
        get { d.bool(forKey: "convertOnOpen") }
        set { d.set(newValue, forKey: "convertOnOpen") }
    }

    static var uppercaseMACs: Bool {
        get { d.bool(forKey: "uppercaseMACs") }
        set { d.set(newValue, forKey: "uppercaseMACs") }
    }

    static var wrapLines: Bool {
        get { d.bool(forKey: "wrapLines") }
        set { d.set(newValue, forKey: "wrapLines") }
    }

    static var fontSize: Double {
        get { d.double(forKey: "fontSize") }
        set {
            d.set(min(48, max(8, newValue)), forKey: "fontSize")
            NotificationCenter.default.post(name: .netEditFontChanged, object: nil)
        }
    }

    static var font: NSFont {
        NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
    }
}
