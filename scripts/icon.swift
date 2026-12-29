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
    NSGradient(starting: c(0x17191C), ending: c(0x43484F))!.draw(in: tile, angle: 90)
    tile.addClip()
    c(0xFFFFFF, 0.2).setStroke(); tile.lineWidth = 8; tile.stroke()
    let ink = NSGradient(starting: c(0xD9DCE1), ending: c(0xFFFFFF))!
    ink.draw(in: NSBezierPath(roundedRect: NSRect(x: 292, y: 352, width: 150, height: 320), xRadius: 75, yRadius: 75), angle: 90)
    c(0xF4F5F7).setStroke()
    let wink = NSBezierPath(); wink.move(to: NSPoint(x: 568, y: 488)); wink.curve(to: NSPoint(x: 752, y: 488), controlPoint1: NSPoint(x: 610, y: 568), controlPoint2: NSPoint(x: 710, y: 568))
    wink.lineWidth = 68; wink.lineCapStyle = .round; wink.stroke()
    return rep.representation(using: .png, properties: [:])!
}
for n in [16, 32, 128, 256, 512] {
    try draw(n).write(to: URL(fileURLWithPath: "\(out)/icon_\(n)x\(n).png"))
    try draw(n * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(n)x\(n)@2x.png"))
}
