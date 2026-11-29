import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
           cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func draw(size: Int) -> Data {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let tile = rounded(82, 84, 860, 860, 207)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 34, color: color(0.03, 0.03, 0.03, 0.43))
    ctx.addPath(tile)
    ctx.setFillColor(color(0.20, 0.20, 0.20))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: rgb, colors: [
        color(0.39, 0.39, 0.39), color(0.22, 0.22, 0.22), color(0.08, 0.08, 0.08)
    ] as CFArray, locations: [0, 0.48, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 155, y: 910),
                           end: CGPoint(x: 900, y: 110), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
    ctx.addPath(rounded(86, 88, 852, 852, 203))
    ctx.setStrokeColor(color(0.85, 0.85, 0.85, 0.34))
    ctx.setLineWidth(8)
    ctx.strokePath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -15), blur: 30, color: color(0.04, 0.04, 0.04, 0.46))
    ctx.addPath(rounded(266, 204, 492, 553, 85))
    ctx.setFillColor(color(0.92, 0.92, 0.92))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(rounded(388, 695, 248, 113, 45))
    ctx.setFillColor(color(0.67, 0.67, 0.67))
    ctx.fillPath()
    ctx.addPath(rounded(345, 589, 334, 37, 18))
    ctx.addPath(rounded(345, 496, 334, 37, 18))
    ctx.addPath(rounded(345, 403, 235, 37, 18))
    ctx.setFillColor(color(0.36, 0.36, 0.36))
    ctx.fillPath()

    ctx.addPath(rounded(591, 218, 202, 202, 101))
    ctx.setFillColor(color(0.72, 0.72, 0.72))
    ctx.fillPath()
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: 635, y: 321))
    ctx.addLine(to: CGPoint(x: 675, y: 281))
    ctx.addLine(to: CGPoint(x: 747, y: 355))
    ctx.setStrokeColor(color(0.16, 0.16, 0.16))
    ctx.setLineWidth(24)
    ctx.strokePath()

    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try draw(size: size * scale).write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
