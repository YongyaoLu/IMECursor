import Cocoa

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources")
let iconset = resources.appendingPathComponent("AppIcon.iconset")

try? FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> NSColor {
    NSColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func drawIcon() {
    // 深色圆角底板
    let backgroundRect = NSRect(x: 92, y: 92, width: 840, height: 840)
    let backgroundPath = NSBezierPath(
        roundedRect: backgroundRect,
        xRadius: 190,
        yRadius: 190
    )

    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    rgb(25, 29, 43).setFill()
    backgroundPath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    let gradient = NSGradient(
        colors: [rgb(47, 54, 78), rgb(20, 23, 35)],
        atLocations: [0.0, 1.0],
        colorSpace: .deviceRGB
    )
    gradient?.draw(in: backgroundPath, angle: -90)

    rgb(255, 255, 255, 0.10).setStroke()
    backgroundPath.lineWidth = 5
    backgroundPath.stroke()

    // 中央白色箭头光标
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 315, y: 795))
    arrow.line(to: NSPoint(x: 315, y: 270))
    arrow.line(to: NSPoint(x: 450, y: 445))
    arrow.line(to: NSPoint(x: 555, y: 260))
    arrow.line(to: NSPoint(x: 660, y: 315))
    arrow.line(to: NSPoint(x: 530, y: 495))
    arrow.line(to: NSPoint(x: 755, y: 495))
    arrow.close()

    NSGraphicsContext.current?.saveGraphicsState()
    let arrowShadow = NSShadow()
    arrowShadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    arrowShadow.shadowBlurRadius = 24
    arrowShadow.shadowOffset = NSSize(width: 0, height: -14)
    arrowShadow.set()
    NSColor.white.setFill()
    arrow.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    let arrowGradient = NSGradient(
        colors: [NSColor.white, rgb(218, 224, 238)],
        atLocations: [0.0, 1.0],
        colorSpace: .deviceRGB
    )
    arrowGradient?.draw(in: arrow, angle: -80)
    rgb(10, 12, 20, 0.18).setStroke()
    arrow.lineWidth = 6
    arrow.stroke()

    // 右下角红绿双色标记，表示两种输入状态
    let badgeRect = NSRect(x: 650, y: 180, width: 220, height: 220)
    let badgePath = NSBezierPath(ovalIn: badgeRect)

    NSGraphicsContext.current?.saveGraphicsState()
    let badgeShadow = NSShadow()
    badgeShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    badgeShadow.shadowBlurRadius = 18
    badgeShadow.shadowOffset = NSSize(width: 0, height: -8)
    badgeShadow.set()
    NSColor.white.setFill()
    badgePath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGraphicsContext.current?.saveGraphicsState()
    badgePath.addClip()
    rgb(255, 69, 58).setFill()
    NSRect(x: 650, y: 180, width: 110, height: 220).fill()
    rgb(50, 215, 75).setFill()
    NSRect(x: 760, y: 180, width: 110, height: 220).fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSColor.white.withAlphaComponent(0.95).setStroke()
    badgePath.lineWidth = 12
    badgePath.stroke()
}

func render(pixelSize: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(pixelSize) / 1024.0)
    transform.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()

    return bitmap.representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, size) in sizes {
    guard let data = render(pixelSize: size) else {
        fatalError("无法生成 \(name)")
    }
    try data.write(to: iconset.appendingPathComponent(name))
}

if let preview = render(pixelSize: 512) {
    try preview.write(to: resources.appendingPathComponent("AppIcon.png"))
}

print("✅ 图标源文件已生成：\(iconset.path)")
