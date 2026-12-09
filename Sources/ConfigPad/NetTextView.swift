import AppKit

final class NetTextView: NSTextView {
    let highlighter = Highlighter(font: Prefs.font)
    private var isConverting = false
    private(set) var wraps = false

    override init(frame: NSRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        NotificationCenter.default.addObserver(self, selector: #selector(fontPrefChanged),
                                               name: .netEditFontChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(vendorDatabaseLoaded),
                                               name: .netEditOUILoaded, object: nil)
    }

    @objc private func vendorDatabaseLoaded() { rehighlightAll() }

    required init?(coder: NSCoder) { fatalError("not supported") }

    private var ns: NSString { string as NSString }
    private var fullRange: NSRange { NSRange(location: 0, length: ns.length) }
    /// The selection, or the whole document when nothing is selected.
    private var targetRange: NSRange {
        let s = selectedRange()
        return s.length > 0 ? s : fullRange
    }

    // MARK: - Editing helpers

    /// Applies several replacements (sorted by location) as a single undoable change.
    func applyReplacements(_ reps: [(NSRange, String)], actionName: String) {
        guard !reps.isEmpty, let ts = textStorage else { return }
        let sel = selectedRange()
        guard shouldChangeText(inRanges: reps.map { NSValue(range: $0.0) },
                               replacementStrings: reps.map { $0.1 }) else { return }
        isConverting = true
        ts.beginEditing()
        for (r, s) in reps.reversed() { ts.replaceCharacters(in: r, with: s) }
        ts.endEditing()
        didChangeText()
        isConverting = false
        undoManager?.setActionName(actionName)

        var before = 0, inside = 0
        for (r, s) in reps {
            let d = (s as NSString).length - r.length
            if NSMaxRange(r) <= sel.location { before += d }
            else if r.location >= sel.location && NSMaxRange(r) <= NSMaxRange(sel) { inside += d }
        }
        setSelectedRange(NSRange(location: max(0, sel.location + before), length: max(0, sel.length + inside)))
    }

    func convertMACs(to f: MACFormat, range: NSRange? = nil, actionName: String) {
        let reps = MAC.replacements(in: ns, range: range ?? targetRange, to: f, uppercase: Prefs.uppercaseMACs)
        applyReplacements(reps, actionName: actionName)
    }

    // MARK: - Automatic MAC conversion

    override func paste(_ sender: Any?) {
        guard Prefs.autoConvert, isEditable,
              let s = NSPasteboard.general.string(forType: .string) else {
            return super.paste(sender)
        }
        insertText(MAC.convert(s, to: .colon, uppercase: Prefs.uppercaseMACs), replacementRange: selectedRange())
    }

    override func didChangeText() {
        super.didChangeText()
        guard Prefs.autoConvert, !isConverting, !hasMarkedText(),
              undoManager?.isUndoing != true, undoManager?.isRedoing != true else { return }
        let text = ns
        let loc = selectedRange().location
        var r = text.paragraphRange(for: NSRange(location: loc, length: 0))
        if loc > 0, loc - 1 < text.length {
            r = NSUnionRange(r, text.paragraphRange(for: NSRange(location: loc - 1, length: 1)))
        }
        // Leave the address the cursor is still typing alone; convert it once you move past it.
        let reps = MAC.replacements(in: text, range: r, to: .colon, uppercase: Prefs.uppercaseMACs)
            .filter { !($0.0.location < loc && loc <= NSMaxRange($0.0)) }
        applyReplacements(reps, actionName: "Convert MAC Address")
    }

    // MARK: - Network menu

    @objc func normalizeMACs(_ sender: Any?) {
        convertMACs(to: .colon, actionName: "Normalize MAC Addresses")
    }
    @objc func convertMACsToCisco(_ sender: Any?) {
        convertMACs(to: .cisco, actionName: "Convert MACs to Cisco Format")
    }
    @objc func convertMACsToWindows(_ sender: Any?) {
        convertMACs(to: .windows, actionName: "Convert MACs to Windows Format")
    }
    @objc func convertMACsToBare(_ sender: Any?) {
        convertMACs(to: .bare, actionName: "Convert MACs to Bare Format")
    }

    @objc func extractMACAddresses(_ sender: Any?) {
        var seen = Set<String>(), out: [String] = []
        for m in MAC.matches(in: ns, range: targetRange) {
            let f = MAC.format(m.hex, as: .colon, uppercase: Prefs.uppercaseMACs)
            guard seen.insert(f).inserted else { continue }
            let vendor = OUIDatabase.shared.vendorDescription(for: m.hex)
            out.append(vendor.isEmpty ? f : f + "  " + vendor)
        }
        openNewDocument(out, empty: "No MAC addresses found.")
    }

    @objc func extractIPAddresses(_ sender: Any?) {
        var seen = Set<String>(), out: [String] = []
        let text = ns
        for m in IPv4.regex.matches(in: text as String, range: targetRange) {
            let ip = text.substring(with: m.range)
            if seen.insert(ip).inserted { out.append(ip) }
        }
        openNewDocument(out, empty: "No IPv4 addresses found.")
    }

    // MARK: MAC vendor lookup

    /// The MAC under the cursor/selection, or the first one in the selection.
    private func macAtCursor() -> MACMatch? {
        let sel = selectedRange()
        let line = ns.paragraphRange(for: sel)
        let ms = MAC.matches(in: ns, range: line)
        return ms.first { NSIntersectionRange($0.range, sel).length > 0
                          || ($0.range.location <= sel.location && sel.location <= NSMaxRange($0.range)) }
            ?? (sel.length > 0 ? MAC.matches(in: ns, range: sel).first : nil)
    }

    @objc func lookUpMACVendor(_ sender: Any?) {
        guard let m = macAtCursor() else { return showMessage("Put the cursor on a MAC address, or select one.") }
        let db = OUIDatabase.shared
        var info = [
            "Colon:    \(MAC.format(m.hex, as: .colon, uppercase: false))",
            "Cisco:    \(MAC.format(m.hex, as: .cisco, uppercase: false))",
            "Windows:  \(MAC.format(m.hex, as: .windows, uppercase: true))",
            "Bare:     \(m.hex)",
            "",
            "Vendor:   \(db.vendor(for: m.hex) ?? (db.isLoaded ? "Unknown" : "Database not downloaded yet"))",
        ]
        info += OUIDatabase.flags(for: m.hex).map { "Note:     " + $0 }
        let text = info.joined(separator: "\n")

        let alert = NSAlert()
        alert.messageText = "MAC Address Info"
        let field = NSTextField(labelWithString: text)
        field.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        field.isSelectable = true
        field.sizeToFit()
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Copy")
        if !db.isLoaded { alert.addButton(withTitle: "Download Vendor Database…") }
        present(alert) { resp in
            if resp == .alertSecondButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            } else if resp == .alertThirdButtonReturn {
                NSApp.sendAction(#selector(AppDelegate.updateVendorDatabase(_:)), to: nil, from: nil)
            }
        }
    }

    // MARK: Config comparison

    private var documentName: String {
        (window?.windowController?.document as? NSDocument)?.displayName ?? "Untitled"
    }

    @objc func compareConfigs(_ sender: Any?) {
        let others = NSDocumentController.shared.documents.compactMap { $0 as? Document }
            .filter { $0.textView !== self }

        let alert = NSAlert()
        alert.messageText = "Compare Configs"
        alert.informativeText = "Compare “\(documentName)” with:"
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 30, width: 320, height: 26), pullsDown: false)
        for d in others { popup.addItem(withTitle: d.displayName) }
        if !others.isEmpty { popup.menu?.addItem(.separator()) }
        popup.addItem(withTitle: "Choose File…")
        let older = NSButton(checkboxWithTitle: "“\(documentName)” is the older version", target: nil, action: nil)
        older.frame = NSRect(x: 0, y: 0, width: 320, height: 22)
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 58))
        box.addSubview(popup)
        box.addSubview(older)
        alert.accessoryView = box
        alert.addButton(withTitle: "Compare")
        alert.addButton(withTitle: "Cancel")

        present(alert) { [weak self] resp in
            guard let self, resp == .alertFirstButtonReturn else { return }
            let idx = popup.indexOfSelectedItem
            let thisIsOlder = older.state == .on
            if idx < others.count {
                let other = others[idx]
                self.runComparison(otherText: other.currentText, otherName: other.displayName, thisIsOlder: thisIsOlder)
            } else {
                let panel = NSOpenPanel()
                panel.message = "Choose a config to compare with “\(self.documentName)”"
                let handler: (NSApplication.ModalResponse) -> Void = { r in
                    guard r == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
                    let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
                    self.runComparison(otherText: text, otherName: url.lastPathComponent, thisIsOlder: thisIsOlder)
                }
                if let w = self.window {
                    DispatchQueue.main.async { panel.beginSheetModal(for: w, completionHandler: handler) }
                } else {
                    handler(panel.runModal())
                }
            }
        }
    }

    private func runComparison(otherText: String, otherName: String, thisIsOlder: Bool) {
        // Normalize MACs on both sides so notation differences don't show up as changes.
        if thisIsOlder {
            Document.openComparison(old: string, oldName: documentName, new: otherText, newName: otherName)
        } else {
            Document.openComparison(old: otherText, oldName: otherName, new: string, newName: documentName)
        }
    }

    // MARK: BetterTerm hand-off

    static var handoffFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NetEdit/Handoff", isDirectory: true)
    }

    /// Sends the selection (or whole document) to BetterTerm's Push Config sheet.
    /// Nothing reaches a device until you confirm there.
    @objc func sendToBetterTerm(_ sender: Any?) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "local.betterterm.app") else {
            return showMessage("BetterTerm isn't installed.")
        }
        var text = ns.substring(with: targetRange)
        // IOS commands need Cisco-style MACs.
        if MAC.matches(in: text as NSString, range: NSRange(location: 0, length: (text as NSString).length)).count > 0 {
            text = MAC.convert(text, to: .cisco, uppercase: false)
        }
        do {
            let dir = Self.handoffFolder
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent(UUID().uuidString + ".txt")
            try text.write(to: file, atomically: true, encoding: .utf8)
            var c = URLComponents()
            c.scheme = "betterterm"; c.host = "push"
            c.queryItems = [URLQueryItem(name: "file", value: file.path)]
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.open([c.url!], withApplicationAt: app, configuration: cfg)
        } catch {
            showMessage("Couldn't hand the text to BetterTerm: \(error.localizedDescription)")
        }
    }

    private func openNewDocument(_ lines: [String], empty: String) {
        guard !lines.isEmpty else { return showMessage(empty) }
        if let doc = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true) as? Document {
            doc.setText(lines.joined(separator: "\n") + "\n")
        }
    }

    @objc func showSubnetInfo(_ sender: Any?) {
        var token = ns.substring(with: selectedRange())
        if token.trimmingCharacters(in: .whitespaces).isEmpty {
            // Grab the address around the cursor, e.g. 10.1.4.0/22
            let allowed = CharacterSet(charactersIn: "0123456789./")
            let text = ns
            var s = selectedRange().location, e = s
            while s > 0, let u = UnicodeScalar(text.character(at: s - 1)), allowed.contains(u) { s -= 1 }
            while e < text.length, let u = UnicodeScalar(text.character(at: e)), allowed.contains(u) { e += 1 }
            token = text.substring(with: NSRange(location: s, length: e - s))
        }
        guard let info = IPv4.subnetInfo(token) else {
            return showMessage("Select an address like 10.1.4.0/22 or 10.1.4.0 255.255.252.0, or put the cursor on one.")
        }
        let alert = NSAlert()
        alert.messageText = "Subnet Info"
        let field = NSTextField(labelWithString: info)
        field.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        field.isSelectable = true
        field.sizeToFit()
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Copy")
        alert.addButton(withTitle: "Insert Below")
        let lineEnd = NSMaxRange(ns.paragraphRange(for: selectedRange()))
        present(alert) { [weak self] resp in
            if resp == .alertSecondButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(info, forType: .string)
            } else if resp == .alertThirdButtonReturn, let self {
                var insert = info + "\n"
                if lineEnd > 0, self.ns.character(at: lineEnd - 1) != 10 { insert = "\n" + insert }
                self.applyReplacements([(NSRange(location: lineEnd, length: 0), insert)], actionName: "Insert Subnet Info")
            }
        }
    }

    // MARK: - Text menu

    private func lineOperation(_ name: String, _ transform: ([String]) -> [String]) {
        let r = ns.paragraphRange(for: targetRange)
        var text = ns.substring(with: r) as NSString
        let nl = text.range(of: "\r\n").location != NSNotFound ? "\r\n" : "\n"
        let trailing = text.hasSuffix(nl)
        if trailing { text = text.substring(to: text.length - (nl as NSString).length) as NSString }
        var out = transform(text.components(separatedBy: nl)).joined(separator: nl)
        if trailing { out += nl }
        applyReplacements([(r, out)], actionName: name)
        setSelectedRange(NSRange(location: r.location, length: (out as NSString).length))
    }

    @objc func sortLinesAlphabetically(_ sender: Any?) {
        lineOperation("Sort Lines") { $0.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    }

    @objc func sortLinesByIP(_ sender: Any?) {
        lineOperation("Sort Lines by IP") { lines in
            lines.enumerated().sorted { a, b in
                switch (IPv4.firstAddress(in: a.element), IPv4.firstAddress(in: b.element)) {
                case let (x?, y?): return x != y ? x < y : a.offset < b.offset
                case (_?, nil): return true
                case (nil, _?): return false
                default: return a.offset < b.offset
                }
            }.map(\.element)
        }
    }

    @objc func removeDuplicateLines(_ sender: Any?) {
        lineOperation("Remove Duplicate Lines") { lines in
            var seen = Set<String>()
            return lines.filter { seen.insert($0).inserted }
        }
    }

    @objc func goToLine(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Go to Line"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.placeholderString = "Line number"
        alert.accessoryView = field
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        present(alert) { [weak self] resp in
            guard resp == .alertFirstButtonReturn, let self,
                  let n = Int(field.stringValue.trimmingCharacters(in: .whitespaces)), n > 0 else { return }
            let text = self.ns
            var loc = 0, line = 1
            while line < n, loc < text.length {
                loc = NSMaxRange(text.lineRange(for: NSRange(location: loc, length: 0)))
                line += 1
            }
            let r = text.lineRange(for: NSRange(location: min(loc, text.length), length: 0))
            self.setSelectedRange(r)
            self.scrollRangeToVisible(r)
            self.showFindIndicator(for: r)
            self.window?.makeFirstResponder(self)
        }
    }

    // MARK: - View menu

    @objc func toggleLineWrap(_ sender: Any?) {
        setWraps(!wraps)
        Prefs.wrapLines = wraps
    }

    func setWraps(_ on: Bool) {
        guard let scroll = enclosingScrollView, let tc = textContainer else { return }
        wraps = on
        let big: CGFloat = 10_000_000
        if on {
            isHorizontallyResizable = false
            tc.widthTracksTextView = true
            setFrameSize(NSSize(width: scroll.contentSize.width, height: frame.height))
            tc.containerSize = NSSize(width: scroll.contentSize.width, height: big)
            scroll.hasHorizontalScroller = false
        } else {
            tc.widthTracksTextView = false
            tc.containerSize = NSSize(width: big, height: big)
            isHorizontallyResizable = true
            scroll.hasHorizontalScroller = true
        }
        (scroll.verticalRulerView as? LineNumberRuler)?.invalidate()
    }

    @objc func increaseEditorFont(_ sender: Any?) { Prefs.fontSize += 1 }
    @objc func decreaseEditorFont(_ sender: Any?) { Prefs.fontSize -= 1 }
    @objc func resetEditorFont(_ sender: Any?) { Prefs.fontSize = 13 }

    @objc private func fontPrefChanged() { applyFont() }

    func applyFont() {
        let f = Prefs.font
        highlighter.font = f
        typingAttributes = [.font: f, .foregroundColor: NSColor.textColor]
        rehighlightAll()
        (enclosingScrollView?.verticalRulerView as? LineNumberRuler)?.invalidate()
    }

    func rehighlightAll() {
        guard let ts = textStorage else { return }
        ts.beginEditing()
        highlighter.highlight(ts, range: NSRange(location: 0, length: ts.length))
        ts.endEditing()
    }

    // MARK: - Menu validation & alerts

    private static let editingActions: Set<Selector> = [
        #selector(normalizeMACs(_:)), #selector(convertMACsToCisco(_:)), #selector(convertMACsToWindows(_:)),
        #selector(convertMACsToBare(_:)), #selector(sortLinesAlphabetically(_:)), #selector(sortLinesByIP(_:)),
        #selector(removeDuplicateLines(_:)),
    ]
    private static let otherActions: Set<Selector> = [
        #selector(extractMACAddresses(_:)), #selector(extractIPAddresses(_:)), #selector(showSubnetInfo(_:)),
        #selector(goToLine(_:)), #selector(increaseEditorFont(_:)), #selector(decreaseEditorFont(_:)),
        #selector(resetEditorFont(_:)), #selector(lookUpMACVendor(_:)), #selector(compareConfigs(_:)),
        #selector(sendToBetterTerm(_:)),
    ]

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let action = item.action else { return super.validateMenuItem(item) }
        if action == #selector(toggleLineWrap(_:)) {
            item.state = wraps ? .on : .off
            return true
        }
        if Self.editingActions.contains(action) { return isEditable }
        if Self.otherActions.contains(action) { return true }
        return super.validateMenuItem(item)
    }

    private func showMessage(_ text: String) {
        let alert = NSAlert()
        alert.messageText = text
        present(alert) { _ in }
    }

    private func present(_ alert: NSAlert, _ handler: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window {
            alert.beginSheetModal(for: window, completionHandler: handler)
        } else {
            handler(alert.runModal())
        }
    }
}
