import AppKit

// Draws the Mterm icon into an .iconset folder: tools/icon.swift <out.iconset>

let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    // Black tile, same shape as MarcelBrowser's.
    let tile = NSBezierPath(
        roundedRect: NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8),
        xRadius: s * 0.18, yRadius: s * 0.18)
    NSColor.black.setFill()
    tile.fill()

    // A handwritten lowercase "t" in light grey, centered on its ink bounds rather than its line box.
    let font = NSFont(name: "BradleyHandITCTT-Bold", size: s * 0.95)
        ?? NSFont(name: "Noteworthy-Bold", size: s * 0.95)
        ?? NSFont.systemFont(ofSize: s * 0.95, weight: .medium)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "t", attributes: [
        .font: font,
        .foregroundColor: NSColor(calibratedWhite: 0.80, alpha: 1),
    ]))
    let context = NSGraphicsContext.current!.cgContext
    context.textPosition = .zero
    let ink = CTLineGetImageBounds(line, context)
    context.textPosition = CGPoint(x: (s - ink.width) / 2 - ink.minX, y: (s - ink.height) / 2 - ink.minY)
    CTLineDraw(line, context)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
    try! render(points * scale).write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
}
