import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws the app icon: a sheet in a seafoam machine, freshly typed, with the platen and two round keys.
let out = CommandLine.arguments[1]
let n = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(n))
ctx.scaleBy(x: 1, y: -1)
func rgb(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}
func vgrad(_ colors: [CGColor], _ locs: [CGFloat], _ y0: CGFloat, _ y1: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locs)!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// Room.
vgrad([rgb(0x2A211A), rgb(0x15110E)], [0, 1], 0, 700)
let glow = CGGradient(colorsSpace: space, colors: [rgb(0x7A5C40, 0.6), rgb(0x7A5C40, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 200), startRadius: 0, endCenter: CGPoint(x: 512, y: 200), endRadius: 560, options: [])

// Paper, wound into the platen.
let paper = CGRect(x: 232, y: 120, width: 560, height: 620)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 30, color: rgb(0x000000, 0.55))
ctx.setFillColor(PaperTone.cream.color)
ctx.fill(paper)
ctx.restoreGState()
ctx.saveGState()
ctx.clip(to: paper)
ctx.draw(PaperTexture.tile(.cream), in: CGRect(x: paper.minX, y: paper.minY, width: 256, height: 256), byTiling: true)
ctx.restoreGState()

// Typing: a small line of text, then two big letters at the type guide.
var fmt = PageFormat()
fmt.pitch = .pica
let renderer = InkRenderer(format: fmt, machineSeed: 0x1957)
func typeLine(_ text: String, red: Bool, k: CGFloat, x: CGFloat, y: CGFloat, seed: Int) {
    let strikes = Array(text).enumerated().compactMap { i, ch -> Strike? in
        ch == " " ? nil : Strike(col: i, width: TypeLayout.isWide(String(ch)) ? 2 : 1, char: String(ch), red: red, index: seed + i)
    }
    ctx.saveGState()
    ctx.translateBy(x: x - PageFormat.margin * k, y: 0)
    ctx.scaleBy(x: k, y: k)
    renderer.draw(strikes, baseline: y / k, in: ctx, deviceScale: k)
    ctx.restoreGState()
}
typeLine("Dear you,", red: false, k: 4.6, x: 290, y: 250, seed: 10)
typeLine("ding!", red: true, k: 4.6, x: 290, y: 330, seed: 40)
typeLine("Aa", red: false, k: 15, x: 300, y: 590, seed: 80)

// The paper curves away into the roller.
let shade = CGGradient(colorsSpace: space, colors: [rgb(0, 0), rgb(0, 0.45)] as CFArray, locations: [0, 1])!
ctx.saveGState()
ctx.clip(to: CGRect(x: paper.minX, y: 640, width: paper.width, height: 100))
ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: 640), end: CGPoint(x: 0, y: 740), options: [])
ctx.restoreGState()

// Platen and knobs.
let roller = CGRect(x: 150, y: 690, width: 724, height: 110)
ctx.saveGState()
ctx.clip(to: CGRect(x: roller.minX, y: roller.minY, width: roller.width, height: roller.height))
vgrad([rgb(0x060606), rgb(0x34322F), rgb(0x141413), rgb(0x030303)], [0, 0.28, 0.55, 1], roller.minY, roller.maxY)
ctx.restoreGState()
ctx.saveGState()
ctx.clip(to: CGRect(x: paper.minX, y: roller.minY, width: paper.width, height: 46))
vgrad([PaperTone.cream.color, rgb(0x9C9282)], [0, 1], roller.minY, roller.minY + 46)
ctx.restoreGState()
for x in [CGFloat(70), 874] {
    let knob = CGPath(roundedRect: CGRect(x: x, y: 650, width: 80, height: 190), cornerWidth: 26, cornerHeight: 26, transform: nil)
    ctx.saveGState()
    ctx.addPath(knob)
    ctx.clip()
    vgrad([rgb(0x55514B), rgb(0x1E1D1B), rgb(0x0A0A09), rgb(0x2A2824)], [0, 0.35, 0.8, 1], 650, 840)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.08))
    ctx.setLineWidth(3)
    var lx = x + 8
    while lx < x + 76 { ctx.move(to: CGPoint(x: lx, y: 652)); ctx.addLine(to: CGPoint(x: lx, y: 838)); lx += 10 }
    ctx.strokePath()
    ctx.restoreGState()
}

// Enamel body.
let body = CGMutablePath()
body.move(to: CGPoint(x: 0, y: 816))
body.addQuadCurve(to: CGPoint(x: 1024, y: 816), control: CGPoint(x: 512, y: 776))
body.addLine(to: CGPoint(x: 1024, y: 1024))
body.addLine(to: CGPoint(x: 0, y: 1024))
body.closeSubpath()
ctx.saveGState()
ctx.addPath(body)
ctx.clip()
vgrad([rgb(0xB3D6CC), rgb(0x86B3A8), rgb(0x4F7D73)], [0, 0.25, 1], 790, 1024)
ctx.restoreGState()
ctx.setStrokeColor(rgb(0xEDE6D3, 0.9))
ctx.setLineWidth(4)
let trim = CGMutablePath()
trim.move(to: CGPoint(x: 0, y: 818))
trim.addQuadCurve(to: CGPoint(x: 1024, y: 818), control: CGPoint(x: 512, y: 778))
ctx.addPath(trim)
ctx.strokePath()

// Two round keys peeking up.
for cx in [CGFloat(372), 652] {
    let c = CGPoint(x: cx, y: 990)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 14, color: rgb(0, 0.5))
    ctx.setFillColor(rgb(0xB9B8B4))
    ctx.fillEllipse(in: CGRect(x: c.x - 96, y: c.y - 96, width: 192, height: 192))
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: c.x - 96, y: c.y - 96, width: 192, height: 192))
    ctx.clip()
    vgrad([rgb(0xFBFAF7), rgb(0x8A8984), rgb(0xE0DFDA), rgb(0x6E6D69)], [0, 0.45, 0.7, 1], c.y - 96, c.y + 96)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: c.x - 84, y: c.y - 84, width: 168, height: 168))
    ctx.clip()
    vgrad([rgb(0x3C3C3E), rgb(0x1A1A1B)], [0, 0.6], c.y - 84, c.y + 84)
    ctx.restoreGState()
}

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("icon written")
