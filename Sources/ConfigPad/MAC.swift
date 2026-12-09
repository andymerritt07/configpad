import Foundation

enum MACFormat {
    case colon      // aa:bb:cc:dd:ee:ff
    case cisco      // aabb.ccdd.eeff
    case windows    // AA-BB-CC-DD-EE-FF
    case bare       // aabbccddeeff
}

struct MACMatch {
    let range: NSRange
    let hex: String   // 12 lowercase hex digits
}

enum MAC {
    private static let h = "[0-9A-Fa-f]"

    /// Recognizes MAC addresses in every common notation:
    ///   aa:bb:cc:dd:ee:ff   a:b:c:d:e:f (Linux/macOS short form)
    ///   aa-bb-cc-dd-ee-ff   aabb.ccdd.eeff (Cisco)   aabb-ccdd-eeff (HPE/H3C)
    ///   aabbccddeeff (bare, must contain at least one a-f letter so plain numbers are left alone)
    static let regex: NSRegularExpression = {
        let colon  = "\(h){1,2}(?::\(h){1,2}){5}"
        let hyphen = "\(h){2}(?:-\(h){2}){5}"
        let cisco  = "\(h){4}\\.\(h){4}\\.\(h){4}"
        let quad   = "\(h){4}-\(h){4}-\(h){4}"
        let bare   = "(?=\(h){0,11}[A-Fa-f])\(h){12}"
        // Not part of a longer word/number, and not a slice of an IPv6 address.
        let before = "(?<![0-9A-Za-z_.\\-])(?<!::)(?<!:\(h){1,4}:)"
        let after  = "(?![0-9A-Za-z_\\-])(?!:\(h))(?!\\.\(h))"
        let pattern = "\(before)(?:\(colon)|\(hyphen)|\(cisco)|\(quad)|\(bare))\(after)"
        return try! NSRegularExpression(pattern: pattern)
    }()

    static func hexDigits(_ token: String) -> String {
        let parts = token.split(whereSeparator: { $0 == ":" || $0 == "-" || $0 == "." })
        if parts.count == 6 {
            return parts.map { $0.count == 1 ? "0" + $0 : String($0) }.joined().lowercased()
        }
        return parts.joined().lowercased()
    }

    static func matches(in s: NSString, range: NSRange) -> [MACMatch] {
        regex.matches(in: s as String, options: [.withTransparentBounds], range: range).map {
            MACMatch(range: $0.range, hex: hexDigits(s.substring(with: $0.range)))
        }
    }

    static func format(_ hex: String, as f: MACFormat, uppercase: Bool) -> String {
        let c = Array(hex)
        func groups(_ n: Int) -> [String] {
            stride(from: 0, to: 12, by: n).map { String(c[$0..<($0 + n)]) }
        }
        switch f {
        case .colon:
            let s = groups(2).joined(separator: ":")
            return uppercase ? s.uppercased() : s
        case .cisco:
            return groups(4).joined(separator: ".")
        case .windows:
            return groups(2).joined(separator: "-").uppercased()
        case .bare:
            return uppercase ? hex.uppercased() : hex
        }
    }

    /// Replacements needed to convert every MAC in `range` to the given format.
    static func replacements(in s: NSString, range: NSRange, to f: MACFormat, uppercase: Bool) -> [(NSRange, String)] {
        matches(in: s, range: range).compactMap { m in
            let new = format(m.hex, as: f, uppercase: uppercase)
            return new == s.substring(with: m.range) ? nil : (m.range, new)
        }
    }

    static func convert(_ text: String, to f: MACFormat, uppercase: Bool) -> String {
        let ns = text as NSString
        let reps = replacements(in: ns, range: NSRange(location: 0, length: ns.length), to: f, uppercase: uppercase)
        guard !reps.isEmpty else { return text }
        let out = NSMutableString(string: ns)
        for (r, s) in reps.reversed() { out.replaceCharacters(in: r, with: s) }
        return out as String
    }
}
