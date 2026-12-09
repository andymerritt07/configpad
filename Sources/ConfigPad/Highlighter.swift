import AppKit

/// Syntax coloring for Cisco-style configs, show output and syslog.
final class Highlighter: NSObject, NSTextStorageDelegate {
    var font: NSFont {
        didSet { boldFont = Self.bold(font) }
    }
    private var boldFont: NSFont

    /// Above this size, skip coloring so huge logs stay fast.
    static let maxLength = 8_000_000

    /// Colors +/- lines in a Config comparison document.
    var diffMode = false

    init(font: NSFont) {
        self.font = font
        self.boldFont = Self.bold(font)
    }

    private static func bold(_ f: NSFont) -> NSFont {
        NSFont.monospacedSystemFont(ofSize: f.pointSize, weight: .bold)
    }

    private struct Rule {
        let regex: NSRegularExpression
        let color: NSColor
        var bold = false
        var group = 0
    }

    private static func rule(_ p: String, _ c: NSColor, bold: Bool = false, group: Int = 0, ci: Bool = false) -> Rule {
        var opts: NSRegularExpression.Options = [.anchorsMatchLines]
        if ci { opts.insert(.caseInsensitive) }
        return Rule(regex: try! NSRegularExpression(pattern: p, options: opts), color: c, bold: bold, group: group)
    }

    private static let sections = [
        "interface", "router", "wlan", "vlan", "line", "ip access-list", "ipv6 access-list", "access-list",
        "policy-map", "class-map", "route-map", "aaa", "radius server", "radius-server", "tacacs server",
        "crypto", "ap profile", "wireless profile", "wireless tag", "wireless rf-tag", "wireless management",
        "wireless mobility", "wireless", "ap dot11", "ap", "dot11", "ntp", "snmp-server", "logging", "hostname",
        "username", "spanning-tree", "ip route", "ip dhcp pool", "ip domain", "ip name-server", "banner",
        "service", "license", "redundancy", "parameter-map", "archive", "boot", "version", "enable", "end",
        "control-plane", "netconf-yang", "restconf", "ip http", "ip ssh", "ipv6 route", "track", "event manager",
    ].map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")

    private static let interfaces =
        #"\b(?:(?:Gigabit|TenGigabit|TwentyFiveGig|FortyGigabit|HundredGig|TwoGigabit|FiveGigabit|AppGigabit|Fast)Ethernet|Ethernet|Port-channel|Vlan|Loopback|Tunnel|Wlan-GigabitEthernet|Dot11Radio|BVI|Gi|Te|Tw|Fo|Hu|Fa|Eth|Po|Lo|Tu|Vl)\s?\d+(?:/\d+)*(?:\.\d+)?\b"#

    private static let rules: [Rule] = [
        rule(#"\b(?:up|connected|success(?:ful)?|authenticated|run|registered|associated|enabled|active|forwarding)\b"#,
             .systemGreen, ci: true),
        rule(#"\b(?:down|err-disabled|notconnect|fail(?:ed|ure|s)?|errors?|denied|timeout|timed out|critical|disabled|deleted|reject(?:ed)?|unreachable|blocking|deauth\w*|disassoc\w*)\b"#,
             .systemRed, ci: true),
        rule("^(?:\(sections))\\b", .systemBlue, bold: true),
        rule(#"^\s*(no)\s"#, .systemRed, bold: true, group: 1),
        rule(#"\bshutdown\b"#, .systemRed, bold: true),
        rule(interfaces, .systemOrange),
        Rule(regex: IPv4.regex, color: .systemTeal),
        rule(#""[^"\n]*""#, .systemBrown),
        rule(#"^[A-Za-z][\w.\-]*(?:\([\w\-]+\))?[#>]"#, .systemIndigo, bold: true),
        rule(#"^\s*[!#].*$"#, .secondaryLabelColor),
    ]

    private static let diffRules: [Rule] = [
        rule(#"^\+ .*$"#, .systemGreen),
        rule(#"^- .*$"#, .systemRed),
        rule(#"^=== .*$"#, .systemBlue, bold: true),
        rule(#"^(?:Config comparison|Summary:.*)$"#, .labelColor, bold: true),
    ]

    private static let syslog = try! NSRegularExpression(pattern: #"%[A-Za-z0-9_]+-([0-7])-[A-Za-z0-9_]+"#)

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        let r = (textStorage.string as NSString).paragraphRange(for: editedRange)
        highlight(textStorage, range: r)
    }

    func highlight(_ ts: NSTextStorage, range: NSRange) {
        ts.setAttributes([.font: font, .foregroundColor: NSColor.textColor], range: range)
        guard ts.length <= Self.maxLength, range.length > 0 else { return }
        let s = ts.string

        for rule in Self.rules {
            rule.regex.enumerateMatches(in: s, options: [.withTransparentBounds], range: range) { m, _, _ in
                guard let m else { return }
                let r = m.range(at: rule.group)
                guard r.location != NSNotFound else { return }
                ts.addAttribute(.foregroundColor, value: rule.color, range: r)
                if rule.bold { ts.addAttribute(.font, value: boldFont, range: r) }
            }
        }

        Self.syslog.enumerateMatches(in: s, options: [.withTransparentBounds], range: range) { m, _, _ in
            guard let m else { return }
            let sev = Int((s as NSString).substring(with: m.range(at: 1))) ?? 6
            let color: NSColor = sev <= 3 ? .systemRed : sev == 4 ? .systemOrange : .systemTeal
            ts.addAttribute(.foregroundColor, value: color, range: m.range)
            if sev <= 4 { ts.addAttribute(.font, value: boldFont, range: m.range) }
        }

        // MAC addresses: color plus a hover tooltip with vendor and randomized/multicast flags.
        let ns = s as NSString
        let oui = OUIDatabase.shared
        for m in MAC.matches(in: ns, range: range) {
            ts.addAttributes([.foregroundColor: NSColor.systemPurple, .font: boldFont,
                              .toolTip: oui.tooltip(for: m.hex)], range: m.range)
        }

        if diffMode {
            for rule in Self.diffRules {
                rule.regex.enumerateMatches(in: s, options: [.withTransparentBounds], range: range) { m, _, _ in
                    guard let m else { return }
                    ts.addAttribute(.foregroundColor, value: rule.color, range: m.range)
                    if rule.bold { ts.addAttribute(.font, value: self.boldFont, range: m.range) }
                }
            }
        }
    }
}
