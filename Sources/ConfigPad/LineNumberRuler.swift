import AppKit

final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?
    private var lineStarts: [Int] = [0]
    private var dirty = true

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 40
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(textChanged), name: NSText.didChangeNotification, object: textView)
        nc.addObserver(self, selector: #selector(redraw), name: NSView.frameDidChangeNotification, object: textView)
        if let clip = scrollView?.contentView {
            clip.postsBoundsChangedNotifications = true
            nc.addObserver(self, selector: #selector(redraw), name: NSView.boundsDidChangeNotification, object: clip)
        }
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    override var isFlipped: Bool { true }

    @objc func textChanged() { invalidate() }
    @objc func redraw() { needsDisplay = true }

    func invalidate() {
        dirty = true
        needsDisplay = true
    }

    private func rebuild() {
        lineStarts = [0]
        guard let s = textView?.string else { return }
        var i = 0
        for c in s.utf16 {
            i += 1
            if c == 10 { lineStarts.append(i) }
        }
        dirty = false
        let digits = max(3, String(lineStarts.count).count)
        let w = ("8" as NSString).size(withAttributes: [.font: labelFont]).width
        let thickness = ceil(CGFloat(digits) * w + 16)
        if thickness != ruleThickness { ruleThickness = thickness }
    }

    private var labelFont: NSFont {
        let size = max(9, (textView?.font?.pointSize ?? 13) - 2)
        return NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
    }

    private func lineIndex(for location: Int) -> Int {
        var lo = 0, hi = lineStarts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lineStarts[mid] <= location { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
        if dirty { rebuild() }

        NSColor.controlBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: bounds.maxX - 1, y: bounds.minY, width: 1, height: bounds.height).fill()

        let attrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: NSColor.secondaryLabelColor]
        let length = (tv.string as NSString).length
        let visible = tv.visibleRect
        let glyphs = lm.glyphRange(forBoundingRect: visible, in: tc)
        let chars = lm.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let inset = tv.textContainerInset.height

        var line = lineIndex(for: chars.location)
        while line < lineStarts.count {
            let start = lineStarts[line]
            if start > NSMaxRange(chars) { break }
            let frag: NSRect
            if start >= length {
                frag = lm.extraLineFragmentRect
                if frag.height == 0 { break }
            } else {
                frag = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: start), effectiveRange: nil)
            }
            let y = convert(NSPoint(x: 0, y: frag.minY + inset), from: tv).y
            if y > bounds.maxY { break }
            let label = "\(line + 1)" as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + (frag.height - size.height) / 2),
                       withAttributes: attrs)
            line += 1
        }
    }
}
