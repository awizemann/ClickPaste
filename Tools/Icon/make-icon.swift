// Draws the ClickPaste app icon (graphite tile, white clipboard with one amber blank, pointer)
// and writes every size the asset catalog needs.
// Usage: swift Tools/Icon/make-icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

func draw(size: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Work in a 1024 canvas with the origin at the top left.
    let s = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: s, y: -s)
    let small = size <= 64   // fewer, bolder details at small sizes

    // Tile: 824 square centred, soft shadow below.
    let tile = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 186)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: rgb(0x000000, 0.30))
    ctx.addPath(tile); ctx.setFillColor(rgb(0x3A3A3C)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(tile); ctx.clip()
    let grad = CGGradient(colorsSpace: space, colors: [rgb(0x545458), rgb(0x2A2A2C)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    ctx.restoreGState()
    ctx.addPath(rounded(CGRect(x: 102, y: 102, width: 820, height: 820), 184)); ctx.setStrokeColor(rgb(0xFFFFFF, 0.10)); ctx.setLineWidth(4); ctx.strokePath()

    // Clipboard.
    let board = CGRect(x: 268, y: 250, width: 420, height: 540)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8 * s), blur: 20 * s, color: rgb(0x000000, 0.35))
    ctx.addPath(rounded(board, 56)); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(rounded(CGRect(x: 388, y: 206, width: 180, height: 96), 34)); ctx.setFillColor(rgb(0xA9A9AE)); ctx.fillPath()
    ctx.addPath(rounded(CGRect(x: 388, y: 206, width: 180, height: 96), 34)); ctx.setStrokeColor(rgb(0x3A3A3C)); ctx.setLineWidth(small ? 0 : 10); if !small { ctx.strokePath() } else { ctx.beginPath() }

    // Text lines, one of them a blank in amber.
    let line = rgb(0xD1D1D6), amber = rgb(0xF0A12B)
    func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: CGColor) {
        ctx.addPath(rounded(CGRect(x: x, y: y, width: w, height: h), h / 2.4)); ctx.setFillColor(c); ctx.fillPath()
    }
    if small {
        bar(328, 372, 300, 64, line)
        bar(328, 480, 190, 84, amber)
    } else {
        bar(328, 362, 300, 40, line)
        bar(328, 446, 170, 64, amber)
        bar(520, 458, 108, 40, line)
        bar(328, 554, 300, 40, line)
        bar(328, 638, 200, 40, line)
    }

    // Pointer.
    let k: CGFloat = small ? 6.6 : 5.6
    let o = small ? CGPoint(x: 520, y: 500) : CGPoint(x: 548, y: 520)
    let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 58), (15, 45), (26, 68), (37, 63), (26, 41), (46, 41)]
    let p = CGMutablePath()
    for (i, pt) in pts.enumerated() {
        let q = CGPoint(x: o.x + pt.0 * k, y: o.y + pt.1 * k)
        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
    }
    p.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8 * s), blur: 18 * s, color: rgb(0x000000, 0.40))
    ctx.setLineJoin(.round); ctx.setLineWidth(small ? 56 : 44); ctx.setStrokeColor(rgb(0xFFFFFF))
    ctx.addPath(p); ctx.strokePath()
    ctx.restoreGState()
    ctx.addPath(p); ctx.setFillColor(rgb(0x1C1C1E)); ctx.fillPath()

    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try draw(size: points * scale).write(to: outDir.appendingPathComponent(name))
    images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: outDir.appendingPathComponent("Contents.json"))
print("wrote \(images.count) images")
