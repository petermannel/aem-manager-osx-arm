// Draws the app icon (all macOS sizes) and the DMG window background.
// Usage: swift scripts/artwork/make-artwork.swift <repo root>
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconSet = root.appendingPathComponent("aem-manager-osx/Assets.xcassets/AppIcon.appiconset")
let dmgDir = root.appendingPathComponent("scripts/dmg")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Renders into a bitmap of width x height pixels; drawing uses a coordinate space of
/// pointWidth x pointHeight (the bitmap size in points), so one drawing serves every resolution.
func render(width: Int, height: Int, pointWidth: CGFloat, pointHeight: CGFloat, _ draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pointWidth, height: pointHeight)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    ctx.imageInterpolation = .high
    NSGraphicsContext.current = ctx
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func symbol(_ name: String, pointSize: CGFloat, colors: [NSColor]) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: colors))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
}

// MARK: app icon

func drawIcon() {
    // Body on Apple's macOS icon grid: 824 x 824 at (100, 100), with a soft drop shadow.
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 28
    shadow.set()
    color(0x1B2A5E).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: color(0x3F7BF0), ending: color(0x1B2A6B))!.draw(in: shape, angle: -90)

    // Subtle top highlight.
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSGradient(starting: NSColor.white.withAlphaComponent(0.18), ending: NSColor.white.withAlphaComponent(0))!
        .draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Cube, the same symbol as in the menu bar.
    let cube = symbol("cube.fill", pointSize: 430, colors: [.white])
    let cubeSize = cube.size
    let cubeRect = NSRect(x: 512 - cubeSize.width / 2 - 20, y: 512 - cubeSize.height / 2 + 10,
                          width: cubeSize.width, height: cubeSize.height)
    NSGraphicsContext.saveGraphicsState()
    let cubeShadow = NSShadow()
    cubeShadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
    cubeShadow.shadowOffset = NSSize(width: 0, height: -10)
    cubeShadow.shadowBlurRadius = 24
    cubeShadow.set()
    cube.draw(in: cubeRect)
    NSGraphicsContext.restoreGraphicsState()

    // Green status dot, as in the menu bar icon of a running instance.
    let dot = NSRect(x: cubeRect.maxX - 150, y: cubeRect.minY - 10, width: 190, height: 190)
    color(0x1B2A6B).setFill()
    NSBezierPath(ovalIn: dot.insetBy(dx: -22, dy: -22)).fill()
    NSGradient(starting: color(0x5BE37D), ending: color(0x23A94B))!.draw(in: NSBezierPath(ovalIn: dot), angle: -90)
}

let iconSizes: [(points: Int, scale: Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
                                              (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [[String: String]] = []
for old in (try? FileManager.default.contentsOfDirectory(atPath: iconSet.path)) ?? [] where old.hasSuffix(".png") {
    try FileManager.default.removeItem(at: iconSet.appendingPathComponent(old))
}
for (points, scale) in iconSizes {
    let pixels = points * scale
    let rep = render(width: pixels, height: pixels, pointWidth: 1024, pointHeight: 1024, drawIcon)
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try rep.representation(using: .png, properties: [:])!.write(to: iconSet.appendingPathComponent(name))
    images.append(["size": "\(points)x\(points)", "idiom": "mac", "filename": name, "scale": "\(scale)x"])
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: iconSet.appendingPathComponent("Contents.json"))

// MARK: DMG background (660 x 400 points; app icon at (170, 190), Applications at (490, 190) from top left)

func drawBackground() {
    let bounds = NSRect(x: 0, y: 0, width: 660, height: 400)
    NSGradient(starting: color(0xF7F8FC), ending: color(0xDCE3F2))!.draw(in: bounds, angle: -90)

    // Arrow from the app to the Applications folder (y = 400 - 190 in AppKit coordinates).
    let y: CGFloat = 210
    let arrowColor = color(0x3F7BF0)
    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: 268, y: y))
    shaft.line(to: NSPoint(x: 368, y: y))
    shaft.lineWidth = 8
    shaft.lineCapStyle = .round
    arrowColor.setStroke()
    shaft.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 394, y: y))
    head.line(to: NSPoint(x: 366, y: y + 18))
    head.line(to: NSPoint(x: 366, y: y - 18))
    head.close()
    head.lineJoinStyle = .round
    head.lineWidth = 4
    arrowColor.setFill()
    arrowColor.setStroke()
    head.fill()
    head.stroke()

    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let text = NSAttributedString(string: "Drag AEM Manager to Applications to install it", attributes: [
        .font: NSFont.systemFont(ofSize: 15, weight: .medium),
        .foregroundColor: color(0x3A4566),
        .paragraphStyle: style,
    ])
    text.draw(in: NSRect(x: 0, y: 62, width: 660, height: 24))
}

try FileManager.default.createDirectory(at: dmgDir, withIntermediateDirectories: true)
for scale in [1, 2] {
    let rep = render(width: 660 * scale, height: 400 * scale, pointWidth: 660, pointHeight: 400, drawBackground)
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try rep.representation(using: .png, properties: [:])!.write(to: dmgDir.appendingPathComponent(name))
}
print("Wrote \(images.count) icon images to \(iconSet.path) and the DMG background to \(dmgDir.path)")
