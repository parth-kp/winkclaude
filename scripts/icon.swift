import AppKit
// swift icon.swift <out.iconset>
let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func c(_ v: Int, _ a: Double = 1) -> NSColor { NSColor(srgbRed: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a) }
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: c(0x07130E), ending: c(0x16382A))!.draw(in: tile, angle: 90)
    tile.addClip()
    NSGradient(colors: [c(0x5DFFA0, 0.5), c(0x5DFFA0, 0)])!.draw(fromCenter: NSPoint(x: 512, y: 530), radius: 0, toCenter: NSPoint(x: 512, y: 530), radius: 470, options: [])
    let key = NSBezierPath(roundedRect: NSRect(x: 232, y: 292, width: 560, height: 440), xRadius: 104, yRadius: 104)
    NSGradient(starting: c(0x14251E), ending: c(0x2C5241))!.draw(in: key, angle: 90)
    c(0xFFFFFF, 0.22).setStroke(); key.lineWidth = 8; key.stroke()
    // One eye open and lit, the other mid-wink.
    c(0xD8FFE8).setFill(); c(0xD8FFE8).setStroke()
    let glow = NSShadow(); glow.shadowColor = c(0x5DFFA0); glow.shadowBlurRadius = 70 * CGFloat(px) / 1024; glow.set()
    NSBezierPath(ovalIn: NSRect(x: 344, y: 452, width: 120, height: 120)).fill()
    let wink = NSBezierPath(); wink.move(to: NSPoint(x: 558, y: 528)); wink.curve(to: NSPoint(x: 688, y: 528), controlPoint1: NSPoint(x: 590, y: 478), controlPoint2: NSPoint(x: 656, y: 478))
    wink.lineWidth = 36; wink.lineCapStyle = .round; wink.stroke()
    return rep.representation(using: .png, properties: [:])!
}
for n in [16, 32, 128, 256, 512] {
    try draw(n).write(to: URL(fileURLWithPath: "\(out)/icon_\(n)x\(n).png"))
    try draw(n * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(n)x\(n)@2x.png"))
}
