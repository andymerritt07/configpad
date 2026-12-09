import Foundation

extension Notification.Name {
    static let netEditOUILoaded = Notification.Name("NetEditOUILoaded")
}

/// MAC vendor (OUI) lookup backed by the IEEE registry, cached in Application Support.
final class OUIDatabase {
    static let shared = OUIDatabase()

    /// Prefix (6, 7 or 9 lowercase hex digits) -> organization name. Main thread only.
    private var table: [String: String] = [:]
    private(set) var isLoaded = false
    var count: Int { table.count }

    static let sources: [(name: String, url: URL)] = [
        ("MA-L", URL(string: "https://standards-oui.ieee.org/oui/oui.csv")!),
        ("MA-M", URL(string: "https://standards-oui.ieee.org/oui28/mam.csv")!),
        ("MA-S", URL(string: "https://standards-oui.ieee.org/oui36/oui36.csv")!),
    ]

    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("NetEdit", isDirectory: true).appendingPathComponent("oui.tsv")
    }

    var lastUpdated: Date? {
        (try? FileManager.default.attributesOfItem(atPath: Self.fileURL.path))?[.modificationDate] as? Date
    }

    // MARK: Loading

    func loadFromDisk() {
        DispatchQueue.global(qos: .utility).async {
            guard let text = try? String(contentsOf: Self.fileURL, encoding: .utf8) else { return }
            var t: [String: String] = [:]
            for line in text.split(separator: "\n") {
                guard let tab = line.firstIndex(of: "\t") else { continue }
                t[String(line[..<tab])] = String(line[line.index(after: tab)...])
            }
            DispatchQueue.main.async { self.install(t) }
        }
    }

    private func install(_ t: [String: String]) {
        table = t
        isLoaded = !t.isEmpty
        NotificationCenter.default.post(name: .netEditOUILoaded, object: nil)
    }

    /// Downloads the IEEE MA-L, MA-M and MA-S registries and rebuilds the local cache.
    func update(completion: @escaping (Result<Int, Error>) -> Void) {
        let group = DispatchGroup()
        var bodies: [Int: Data] = [:]
        var failure: String?
        for (i, src) in Self.sources.enumerated() {
            var req = URLRequest(url: src.url, timeoutInterval: 60)
            req.setValue("Mozilla/5.0 (Macintosh) ConfigPad/1.1", forHTTPHeaderField: "User-Agent")
            group.enter()
            URLSession.shared.dataTask(with: req) { data, resp, err in
                DispatchQueue.main.async {
                    let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
                    if let data, status == 200 { bodies[i] = data }
                    else if i == 0 { failure = err?.localizedDescription ?? "HTTP status \(status)" }
                    group.leave()
                }
            }.resume()
        }
        group.notify(queue: .main) {
            guard bodies[0] != nil else {
                return completion(.failure(NSError(domain: "ConfigPad", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Could not download the IEEE registry: \(failure ?? "unknown error")"])))
            }
            DispatchQueue.global(qos: .userInitiated).async {
                var t: [String: String] = [:]
                // MA-L first so the longer MA-M / MA-S prefixes can be checked before it at lookup time.
                for i in 0..<Self.sources.count {
                    guard let d = bodies[i] else { continue }
                    for (prefix, name) in Self.parseRegistry(d) { t[prefix] = name }
                }
                let tsv = t.map { "\($0.key)\t\($0.value)" }.sorted().joined(separator: "\n")
                do {
                    try FileManager.default.createDirectory(at: Self.fileURL.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)
                    try tsv.write(to: Self.fileURL, atomically: true, encoding: .utf8)
                } catch {
                    return DispatchQueue.main.async { completion(.failure(error)) }
                }
                DispatchQueue.main.async {
                    self.install(t)
                    completion(.success(t.count))
                }
            }
        }
    }

    /// Parses an IEEE registry CSV: Registry,Assignment,Organization Name,Organization Address
    static func parseRegistry(_ data: Data) -> [(String, String)] {
        let text = String(decoding: data, as: UTF8.self)
        var out: [(String, String)] = []
        for row in parseCSV(text) where row.count >= 3 && row[0] != "Registry" {
            let prefix = row[1].trimmingCharacters(in: .whitespaces).lowercased()
            let name = row[2].trimmingCharacters(in: .whitespacesAndNewlines)
            guard [6, 7, 9].contains(prefix.count), !name.isEmpty,
                  prefix.allSatisfy(\.isHexDigit) else { continue }
            out.append((prefix, name))
        }
        return out
    }

    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var inQuotes = false
        let s = Array(text.unicodeScalars)
        var i = 0
        while i < s.count {
            let c = s[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < s.count && s[i + 1] == "\"" { field.unicodeScalars.append(c); i += 1 }
                    else { inQuotes = false }
                } else {
                    field.unicodeScalars.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n":
                    row.append(field); field = ""
                    rows.append(row); row = []
                case "\r": break
                default: field.unicodeScalars.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }

    // MARK: Lookup

    /// `hex` is 12 lowercase hex digits.
    func vendor(for hex: String) -> String? {
        for n in [9, 7, 6] {
            if let v = table[String(hex.prefix(n))] { return v }
        }
        return nil
    }

    static func flags(for hex: String) -> [String] {
        guard let first = UInt8(hex.prefix(2), radix: 16) else { return [] }
        if hex == "ffffffffffff" { return ["Broadcast address"] }
        var f: [String] = []
        if first & 1 == 1 { f.append("Multicast (group) address") }
        if first & 2 == 2 { f.append("Locally administered – likely a randomized/private MAC") }
        return f
    }

    /// One-line vendor description for tooltips and extracts.
    func vendorDescription(for hex: String) -> String {
        if let v = vendor(for: hex) { return v }
        if let first = UInt8(hex.prefix(2), radix: 16), first & 2 == 2 { return "(randomized / locally administered)" }
        return isLoaded ? "(unknown vendor)" : ""
    }

    func tooltip(for hex: String) -> String {
        var lines = [MAC.format(hex, as: .colon, uppercase: false)]
        if let v = vendor(for: hex) {
            lines.append("Vendor: \(v)")
        } else if !isLoaded {
            lines.append("Vendor: database not downloaded (Network ▸ Update MAC Vendor Database…)")
        } else if Self.flags(for: hex).isEmpty {
            lines.append("Vendor: unknown")
        }
        lines += Self.flags(for: hex)
        return lines.joined(separator: "\n")
    }
}
