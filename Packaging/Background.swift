import AppKit

typealias F = CGFloat
func c(_ v: Int) -> NSColor {
  NSColor(srgbRed: F(v >> 16) / 255, green: F(v >> 8 & 255) / 255, blue: F(v & 255) / 255, alpha: 1)
}
let ink = 0x20211f
let paper = 0xebeae6
let mint = 0x42e58b
let green = 0x00894b
func box(_ x: F, _ y: F, _ w: F, _ h: F, _ r: F, _ color: Int, _ end: Int? = nil, _ shadow: F = 0) {
  NSGraphicsContext.saveGraphicsState()
  let p = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
  if shadow > 0 {
    let s = NSShadow()
    s.shadowBlurRadius = shadow
    s.shadowOffset = NSSize(width: 0, height: shadow * -0.45)
    s.shadowColor = NSColor.black.withAlphaComponent(0.23)
    s.set()
  }
  c(color).setFill()
  p.fill()
  NSGraphicsContext.restoreGraphicsState()
  if let end { NSGradient(starting: c(color), ending: c(end))!.draw(in: p, angle: 90) }
}
func label(
  _ t: String, _ x: F, _ y: F, _ size: F, _ color: Int, _ weight: NSFont.Weight = .regular,
  _ mono: Bool = false, _ center: Bool = false, _ k: F = 0
) {
  let f =
    mono
    ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
    : NSFont.systemFont(ofSize: size, weight: weight)
  let a = NSAttributedString(
    string: t, attributes: [.font: f, .foregroundColor: c(color), .kern: k])
  a.draw(at: NSPoint(x: x - (center ? a.size().width / 2 : 0), y: y))
}
func render(_ w: Int, _ h: Int, _ path: String, _ draw: () -> Void) throws {
  let b = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  let g = NSGraphicsContext(bitmapImageRep: b)!
  NSGraphicsContext.current = NSGraphicsContext(cgContext: g.cgContext, flipped: true)
  g.cgContext.translateBy(x: 0, y: F(h))
  g.cgContext.scaleBy(x: 1, y: -1)
  draw()
  NSGraphicsContext.restoreGraphicsState()
  try b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
func arrow(_ x: F, _ y: F, _ length: F, _ h: F, _ width: F, _ col: Int) {
  let l = NSBezierPath()
  l.lineWidth = width
  l.lineCapStyle = .round
  l.lineJoinStyle = .round
  l.move(to: .init(x: x - length / 2, y: y))
  l.line(to: .init(x: x + length / 2, y: y))
  l.move(to: .init(x: x + length / 2 - h, y: y - h))
  l.line(to: .init(x: x + length / 2, y: y))
  l.line(to: .init(x: x + length / 2 - h, y: y + h))
  c(col).setStroke()
  l.stroke()
}
let path = CommandLine.arguments[1]
let version = CommandLine.arguments[2]
for scale in [1, 2] {
  let file = path + (scale == 1 ? ".png" : "@2x.png")
  try render(640 * scale, 436 * scale, file) {
    let t = NSAffineTransform()
    t.scale(by: F(scale))
    t.concat()
    box(0, 0, 640, 436, 0, 0x232425)
    label("Pocket Palette", 320, 34, 29, 0xf3f2eb, .semibold, false, true, -1)
    label("SMC-PAD POCKET   /   V" + version, 320, 73, 11, mint, .medium, true, true, 0.7)
    for j in 0..<6 {
      box(
        257 + F(j) * 14, 164, 6, 6, 1,
        [0x414a46, 0x41574c, 0x406e55, 0x408961, 0x40a66c, mint][j])
    }
    for x: F in [158, 482] { box(x - 84, 223, 168, 27, 7, 0xdce0dc) }
    arrow(364, 167, 44, 11, 3, mint)
    label(
      "Drag Pocket Palette to Applications.", 320, 282, 15, 0xf3f2eb, .semibold, false, true, -0.1)
    label("Pocket Palette を「アプリケーション」にドラッグ", 320, 306, 12, 0xb8bbb9, .medium, false, true)
  }
}
