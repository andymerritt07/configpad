import Foundation

/// Section-aware comparison of Cisco-style configs.
/// Top-level (unindented) lines start sections; indented lines belong to the section above them,
/// keyed by their parent chain so `address-family` blocks etc. don't get mixed up.
/// Comments, blank lines and volatile lines are ignored, and line order inside a section doesn't matter.
enum ConfigDiff {
    struct Section {
        let header: String
        var children: [String] = []   // keys: parent › child path
    }

    private static let ignoredTopLevel = [
        "Building configuration", "Current configuration", "ntp clock-period", "end",
    ]

    static func parse(_ text: String) -> [Section] {
        var sections: [Section] = []
        var stack: [(indent: Int, text: String)] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("!") { continue }
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            if indent == 0 {
                if ignoredTopLevel.contains(where: { trimmed.hasPrefix($0) }) { continue }
                sections.append(Section(header: trimmed))
                stack = [(0, trimmed)]
                continue
            }
            if sections.isEmpty { sections.append(Section(header: "")); stack = [(0, "")] }
            while stack.count > 1, let last = stack.last, last.indent >= indent { stack.removeLast() }
            let path = stack.dropFirst().map(\.text) + [trimmed]
            sections[sections.count - 1].children.append(path.joined(separator: " › "))
            stack.append((indent, trimmed))
        }
        return sections
    }

    /// Lines of `a` that are not in `b`, counting duplicates, in `a`'s order.
    private static func missing(_ a: [String], from b: [String]) -> [String] {
        var counts: [String: Int] = [:]
        for x in b { counts[x, default: 0] += 1 }
        return a.filter { x in
            if let n = counts[x], n > 0 { counts[x] = n - 1; return false }
            return true
        }
    }

    private static func show(_ key: String) -> String {
        let parts = key.components(separatedBy: " › ")
        let indent = String(repeating: "  ", count: parts.count)
        if parts.count == 1 { return indent + key }
        return indent + parts.last! + "    ⟨in " + parts.dropLast().joined(separator: " › ") + "⟩"
    }

    static func compare(old: String, new: String, oldName: String, newName: String) -> String {
        let a = parse(old), b = parse(new)

        // Merge repeated headers (some configs repeat e.g. "interface X" blocks).
        func index(_ s: [Section]) -> (order: [String], map: [String: [String]]) {
            var order: [String] = [], map: [String: [String]] = [:]
            for sec in s {
                if map[sec.header] == nil { order.append(sec.header) }
                map[sec.header, default: []] += sec.children
            }
            return (order, map)
        }
        let (aOrder, aMap) = index(a)
        let (bOrder, bMap) = index(b)

        // Single-line top-level settings (hostname, ip route, …) are compared as one "global" block.
        let aGlobal = aOrder.filter { aMap[$0]!.isEmpty && (bMap[$0]?.isEmpty ?? true) }
        let bGlobal = bOrder.filter { bMap[$0]!.isEmpty && (aMap[$0]?.isEmpty ?? true) }
        let globalRemoved = missing(aGlobal, from: bGlobal)
        let globalAdded = missing(bGlobal, from: aGlobal)

        var changed: [String] = [], added: [String] = [], removed: [String] = []
        for h in bOrder where !(bMap[h]!.isEmpty && (aMap[h]?.isEmpty ?? true)) {
            guard let oldKids = aMap[h] else { added.append(h); continue }
            let newKids = bMap[h]!
            if !missing(oldKids, from: newKids).isEmpty || !missing(newKids, from: oldKids).isEmpty {
                changed.append(h)
            }
        }
        for h in aOrder where bMap[h] == nil && !aMap[h]!.isEmpty { removed.append(h) }

        var out: [String] = [
            "Config comparison",
            "  Old: \(oldName)",
            "  New: \(newName)",
            "",
        ]
        let globalCount = globalAdded.count + globalRemoved.count
        if changed.isEmpty && added.isEmpty && removed.isEmpty && globalCount == 0 {
            out.append("No differences (comments, blank lines and line order within sections are ignored).")
            return out.joined(separator: "\n") + "\n"
        }
        out.append("Summary: \(changed.count) section(s) changed, \(added.count) added, \(removed.count) removed, "
                   + "\(globalCount) global line(s) differ")
        out.append("")

        if globalCount > 0 {
            out.append("=== Global settings")
            out += globalRemoved.map { "- " + $0 }
            out += globalAdded.map { "+ " + $0 }
            out.append("")
        }
        for h in changed {
            out.append("=== Changed: \(h.isEmpty ? "(no section)" : h)")
            out += missing(aMap[h]!, from: bMap[h]!).map { "- " + show($0) }
            out += missing(bMap[h]!, from: aMap[h]!).map { "+ " + show($0) }
            out.append("")
        }
        for h in added {
            out.append("=== Added: \(h)")
            out.append("+ " + h)
            out += bMap[h]!.map { "+ " + show($0) }
            out.append("")
        }
        for h in removed {
            out.append("=== Removed: \(h)")
            out.append("- " + h)
            out += aMap[h]!.map { "- " + show($0) }
            out.append("")
        }
        return out.joined(separator: "\n")
    }
}
