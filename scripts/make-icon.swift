import AppKit
let out = CommandLine.arguments[1]
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px), inset = s * 0.09
    let r = NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset)
    let path = NSBezierPath(roundedRect: r, xRadius: s * 0.19, yRadius: s * 0.19)
    NSGradient(starting: NSColor(red: 0.06, green: 0.12, blue: 0.28, alpha: 1), ending: NSColor(red: 0.05, green: 0.45, blue: 0.62, alpha: 1))!.draw(in: path, angle: -60)
    // network nodes
    NSColor(white: 1, alpha: 0.18).setStroke()
    let pts = [NSPoint(x: 0.28, y: 0.30), NSPoint(x: 0.50, y: 0.22), NSPoint(x: 0.72, y: 0.30)].map { NSPoint(x: $0.x*s, y: $0.y*s) }
    let line = NSBezierPath(); line.lineWidth = s*0.012
    line.move(to: pts[0]); line.line(to: pts[1]); line.line(to: pts[2]); line.stroke()
    NSColor(red: 0.45, green: 0.95, blue: 0.85, alpha: 0.9).setFill()
    for p in pts { NSBezierPath(ovalIn: NSRect(x: p.x - s*0.03, y: p.y - s*0.03, width: s*0.06, height: s*0.06)).fill() }
    // MAC text
    let font = NSFont.monospacedSystemFont(ofSize: s * 0.17, weight: .bold)
    for (i, t) in ["aa:bb", "cc:dd"].enumerated() {
        let a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: i == 0 ? NSColor.white : NSColor(red: 0.45, green: 0.95, blue: 0.85, alpha: 1)]
        let sz = (t as NSString).size(withAttributes: a)
        (t as NSString).draw(at: NSPoint(x: (s - sz.width)/2, y: s*0.60 - CGFloat(i)*s*0.19), withAttributes: a)
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
let fm = FileManager.default
try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
for b in [16, 32, 128, 256, 512] {
    try! render(b).write(to: URL(fileURLWithPath: "\(out)/icon_\(b)x\(b).png"))
    try! render(b*2).write(to: URL(fileURLWithPath: "\(out)/icon_\(b)x\(b)@2x.png"))
}
