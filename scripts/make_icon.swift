// Draws the Temae app icon (an iron tea kettle, 茶釜, with one wisp of
// steam) and writes every size into the macOS AppIcon set.
//
//   swift scripts/make_icon.swift [output-dir]
//
// The artwork is defined on a 120×120 tile and scaled onto the standard
// macOS 1024 canvas (824 px body, 100 px margin), like Chanoma's icon.
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "macos/Runner/Assets.xcassets/AppIcon.appiconset"

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1)
}

let paper = color(0xF3EEE4)
let paperEdge = color(0xD9CFBF)
let iron = color(0x3A3B38)
let ironLow = color(0x2E2F2C)
let ironLight = color(0x55564F)
let ironDot = color(0x4E4F4A)
let matcha = color(0x8FA37A)

func render(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(size) / 1024
    // Flip to a top-left origin and map the 120-unit tile onto the body.
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: 1, y: -1)
    ctx.translateBy(x: 100 * s, y: 100 * s)
    let k = 824 * s / 120
    ctx.scaleBy(x: k, y: k)

    let tile = CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 120, height: 120),
        cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.addPath(tile)
    ctx.setFillColor(paper)
    ctx.fillPath()
    ctx.addPath(tile)
    ctx.setStrokeColor(paperEdge)
    ctx.setLineWidth(max(0.5, 1 / k))
    ctx.strokePath()

    // One wisp of steam rising from the lid.
    let steam = CGMutablePath()
    steam.move(to: CGPoint(x: 59, y: 30))
    steam.addCurve(
        to: CGPoint(x: 62, y: 12),
        control1: CGPoint(x: 52, y: 23), control2: CGPoint(x: 69, y: 19))
    ctx.addPath(steam)
    ctx.setStrokeColor(matcha)
    ctx.setLineWidth(2.6)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // Body: a round iron pot.
    let bodyRect = CGRect(x: 22, y: 46, width: 76, height: 52)
    let body = CGPath(ellipseIn: bodyRect, transform: nil)
    ctx.addPath(body)
    ctx.setFillColor(iron)
    ctx.fillPath()

    // Below the flange the iron sits a little darker, in shadow.
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    ctx.setFillColor(ironLow)
    ctx.fill(CGRect(x: 0, y: 81, width: 120, height: 40))

    // 霰 (arare): the raised dots cast into the shoulder.
    ctx.setFillColor(ironDot)
    for (row, y) in [56.0, 63.0, 70.0].enumerated() {
        let offset = row % 2 == 0 ? 0.0 : 3.5
        var x = 31.0 + offset
        while x < 92 {
            ctx.fillEllipse(in: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8))
            x += 7
        }
    }
    ctx.restoreGState()

    // 羽 (hane): the flange around the waist.
    ctx.addPath(CGPath(
        roundedRect: CGRect(x: 18, y: 77, width: 84, height: 5),
        cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
    ctx.setFillColor(ironLight)
    ctx.fillPath()

    // 鐶付 (kantsuki): the two lugs for the carrying rings.
    ctx.setFillColor(ironLight)
    for x in [25.5, 94.5] {
        ctx.fillEllipse(in: CGRect(x: x - 3.5, y: 58.5, width: 7, height: 7))
    }

    // Lid and its knob.
    ctx.addPath(CGPath(
        roundedRect: CGRect(x: 41, y: 43, width: 38, height: 6),
        cornerWidth: 3, cornerHeight: 3, transform: nil))
    ctx.setFillColor(ironLight)
    ctx.fillPath()
    ctx.fillEllipse(in: CGRect(x: 56, y: 38.5, width: 8, height: 6))

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 64, 128, 256, 512, 1024] {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("app_icon_\(size).png")
    try! render(size: size).write(to: url)
    print("wrote \(url.path)")
}
