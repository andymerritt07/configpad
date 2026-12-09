import AppKit

@objc(Document)
final class Document: NSDocument {
    private var text = ""
    private(set) var textView: NetTextView?
    /// Title for generated documents (e.g. comparisons).
    var customName: String?

    override var displayName: String! {
        get { customName ?? super.displayName }
        set { super.displayName = newValue }
    }

    var currentText: String { textView?.string ?? text }

    /// Files to open exactly as saved (no MAC conversion), e.g. config backups from BetterTerm.
    static var rawOpenPaths = Set<String>()

    /// Opens a section-aware comparison in a new tab.
    static func openComparison(old: String, oldName: String, new: String, newName: String) {
        // Normalize MACs on both sides so notation differences don't show up as changes.
        let a = MAC.convert(old, to: .colon, uppercase: false)
        let b = MAC.convert(new, to: .colon, uppercase: false)
        let report = ConfigDiff.compare(old: a, new: b, oldName: oldName, newName: newName)
        guard let doc = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(false) as? Document else { return }
        doc.customName = "Diff – \(oldName) → \(newName)"
        doc.makeWindowControllers()
        doc.textView?.highlighter.diffMode = true
        doc.setText(report, markEdited: false)
        doc.showWindows()
    }

    override class var autosavesInPlace: Bool { true }

    // MARK: Saving as plain text

    static let plainText = "public.plain-text"

    /// New documents save as .txt; files opened with another extension (.cfg, .log) keep it on Save.
    override func writableTypes(for op: NSDocument.SaveOperationType) -> [String] {
        var types = [Self.plainText]
        if let t = fileType, t != Self.plainText, op != .saveAsOperation { types.insert(t, at: 0) }
        return types
    }

    override func fileNameExtension(forType typeName: String, saveOperation: NSDocument.SaveOperationType) -> String? {
        typeName == Self.plainText ? "txt" : super.fileNameExtension(forType: typeName, saveOperation: saveOperation)
    }

    override func prepareSavePanel(_ panel: NSSavePanel) -> Bool {
        panel.allowsOtherFileTypes = true      // type .cfg or .log if you prefer
        panel.isExtensionHidden = false
        panel.canSelectHiddenExtension = true
        return true
    }

    override func makeWindowControllers() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 420, height: 260)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "NetEditDocument"

        let scroll = NSScrollView(frame: window.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true

        // TextKit 1 stack (needed for the line-number ruler).
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 10_000_000, height: 10_000_000))
        container.widthTracksTextView = false
        layout.addTextContainer(container)

        let tv = NetTextView(frame: NSRect(origin: .zero, size: scroll.contentSize), textContainer: container)
        tv.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        tv.maxSize = NSSize(width: 10_000_000, height: 10_000_000)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = true
        tv.autoresizingMask = [.width]
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.smartInsertDeleteEnabled = false
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.font = Prefs.font
        tv.typingAttributes = [.font: Prefs.font, .foregroundColor: NSColor.textColor]
        storage.delegate = tv.highlighter

        scroll.documentView = tv
        scroll.verticalRulerView = LineNumberRuler(textView: tv)
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true

        window.contentView = scroll
        let wc = NSWindowController(window: window)
        wc.shouldCascadeWindows = true
        window.center()
        addWindowController(wc)

        textView = tv
        tv.string = text
        tv.setWraps(Prefs.wrapLines)
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        window.makeFirstResponder(tv)

        let raw = fileURL.map { Document.rawOpenPaths.remove($0.standardizedFileURL.path) != nil } ?? false
        if Prefs.convertOnOpen, fileURL != nil, !raw {
            tv.convertMACs(to: .colon, range: NSRange(location: 0, length: (tv.string as NSString).length),
                           actionName: "Normalize MAC Addresses")
            tv.setSelectedRange(NSRange(location: 0, length: 0))
        }
    }

    /// Fills a new untitled document (used by Extract commands).
    func setText(_ s: String, markEdited: Bool = true) {
        text = s
        textView?.string = s
        if markEdited { updateChangeCount(.changeDone) }
    }

    override func data(ofType typeName: String) throws -> Data {
        Data((textView?.string ?? text).utf8)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? String(decoding: data, as: UTF8.self)
        textView?.string = text
    }
}
