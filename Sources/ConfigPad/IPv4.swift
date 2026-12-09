import Foundation

enum IPv4 {
    private static let octet = "(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)"

    /// IPv4 address with optional /prefix.
    static let regex = try! NSRegularExpression(
        pattern: "(?<![\\d.])\(octet)(?:\\.\(octet)){3}(?:/(?:3[0-2]|[12]?\\d))?(?!\\d)(?!\\.\\d)")

    static func parse(_ s: String) -> UInt32? {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var v: UInt32 = 0
        for p in parts {
            guard let n = UInt32(p), n <= 255 else { return nil }
            v = (v << 8) | n
        }
        return v
    }

    static func string(_ v: UInt32) -> String {
        "\(v >> 24 & 255).\(v >> 16 & 255).\(v >> 8 & 255).\(v & 255)"
    }

    static func mask(prefix: Int) -> UInt32 {
        prefix == 0 ? 0 : UInt32.max << UInt32(32 - prefix)
    }

    static func prefix(fromMask m: UInt32) -> Int? {
        let p = m.nonzeroBitCount
        return mask(prefix: p) == m ? p : nil
    }

    /// First IPv4 address in a line, as a number (for sorting).
    static func firstAddress(in line: String) -> UInt32? {
        let ns = line as NSString
        guard let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let token = ns.substring(with: m.range).split(separator: "/").first.map(String.init) ?? ""
        return parse(token)
    }

    /// Accepts "10.1.4.20/22", "10.1.4.20 255.255.252.0" or "10.1.4.20/255.255.252.0".
    static func subnetInfo(_ input: String) -> String? {
        let parts = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0 == "/" || $0 == " " || $0 == "\t" })
            .map(String.init)
        guard parts.count == 2, let addr = parse(parts[0]) else { return nil }
        let prefix: Int
        if let p = Int(parts[1]), (0...32).contains(p) {
            prefix = p
        } else if let m = parse(parts[1]), let p = self.prefix(fromMask: m) {
            prefix = p
        } else if let w = parse(parts[1]), let p = self.prefix(fromMask: ~w) {
            prefix = p   // wildcard mask (ACL style)
        } else {
            return nil
        }
        let m = mask(prefix: prefix)
        let network = addr & m
        let broadcast = network | ~m
        let total = UInt64(1) << UInt64(32 - prefix)
        let first: UInt32, last: UInt32, usable: UInt64
        switch prefix {
        case 32: (first, last, usable) = (network, network, 1)
        case 31: (first, last, usable) = (network, broadcast, 2)
        default: (first, last, usable) = (network + 1, broadcast - 1, total - 2)
        }
        let nf = NumberFormatter(); nf.numberStyle = .decimal
        func n(_ x: UInt64) -> String { nf.string(from: NSNumber(value: x)) ?? "\(x)" }
        return """
        Address:      \(string(addr))/\(prefix)
        Network:      \(string(network))/\(prefix)
        Netmask:      \(string(m))
        Wildcard:     \(string(~m))
        Broadcast:    \(prefix >= 31 ? "n/a" : string(broadcast))
        Host range:   \(string(first)) – \(string(last))
        Usable hosts: \(n(usable))  (total \(n(total)))
        """
    }
}
