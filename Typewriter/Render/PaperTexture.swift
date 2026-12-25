import CoreGraphics
import Foundation

enum PaperTone: String, Codable, CaseIterable, Identifiable {
    case white, cream, aged
    var id: String { rawValue }

    var rgb: (Double, Double, Double) {
        switch self {
        case .white: return (0.973, 0.970, 0.958)
        case .cream: return (0.958, 0.930, 0.862)
        case .aged: return (0.918, 0.862, 0.742)
        }
    }

    /// How much tooth, cloudiness and browning the sheet shows.
    var wear: Double {
        switch self {
        case .white: return 0.55
        case .cream: return 0.8
        case .aged: return 1.25
        }
    }

    var color: CGColor { CGColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1) }
}

/// Procedural paper: a seamless surface tile, and whole sheets for the PDF.
enum PaperTexture {
    static let tilePixels = 256
    /// One tile covers this many paper points (4 px per point).
    static let tilePoints: CGFloat = 64

    private static var tiles: [PaperTone: CGImage] = [:]
    private static let lock = NSLock()

    static func tile(_ tone: PaperTone) -> CGImage {
        lock.lock()
        defer { lock.unlock() }
        if let t = tiles[tone] { return t }
        let t = makeTile(tone)
        tiles[tone] = t
        return t
    }

    private static func makeTile(_ tone: PaperTone) -> CGImage {
        let n = tilePixels
        var r = Rand(0xBA9E_0000 &+ UInt64(tone.wear * 1000))
        func lattice(_ cells: Int) -> [Double] { (0..<cells * cells).map { _ in r.unit() - 0.5 } }
        func sample(_ grid: [Double], _ cells: Int, _ x: Int, _ y: Int) -> Double {
            let fx = Double(x) / Double(n) * Double(cells), fy = Double(y) / Double(n) * Double(cells)
            let x0 = Int(fx) % cells, y0 = Int(fy) % cells
            let x1 = (x0 + 1) % cells, y1 = (y0 + 1) % cells
            let tx = fx - fx.rounded(.down), ty = fy - fy.rounded(.down)
            let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
            let a = grid[y0 * cells + x0] + (grid[y0 * cells + x1] - grid[y0 * cells + x0]) * sx
            let b = grid[y1 * cells + x0] + (grid[y1 * cells + x1] - grid[y1 * cells + x0]) * sx
            return a + (b - a) * sy
        }
        let g4 = lattice(4), g16 = lattice(16), g64 = lattice(64)
        let (br, bg, bb) = tone.rgb
        let wear = tone.wear
        var px = [UInt8](repeating: 255, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let cloud = sample(g4, 4, x, y) * 0.022 + sample(g16, 16, x, y) * 0.014
                let tooth = sample(g64, 64, x, y) * 0.016 + (r.unit() - 0.5) * 0.012
                let v = 1 + (cloud + tooth) * wear
                let i = (y * n + x) * 4
                px[i] = UInt8(min(255, max(0, br * v * 255)))
                px[i + 1] = UInt8(min(255, max(0, bg * v * 255)))
                px[i + 2] = UInt8(min(255, max(0, bb * (v - 0.004 * wear) * 255)))
                px[i + 3] = 255
            }
        }
        return px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            drawFibers(in: ctx, size: CGFloat(n), count: 46, rand: &r, strength: wear)
            return ctx.makeImage()!
        }
    }

    /// Short curved fibers, drawn wrapped around the edges so the tile stays seamless.
    private static func drawFibers(in ctx: CGContext, size: CGFloat, count: Int, rand r: inout Rand, strength: Double) {
        ctx.setLineCap(.round)
        for _ in 0..<count {
            let start = CGPoint(x: r.unit() * Double(size), y: r.unit() * Double(size))
            let len = 6 + r.unit() * 26
            let a = r.unit() * .pi * 2
            let bend = r.signed() * 0.6
            let end = CGPoint(x: start.x + cos(a) * len, y: start.y + sin(a) * len)
            let ctrl = CGPoint(x: (start.x + end.x) / 2 + cos(a + .pi / 2) * len * bend,
                               y: (start.y + end.y) / 2 + sin(a + .pi / 2) * len * bend)
            let dark = r.unit() < 0.6
            let alpha = (0.025 + r.unit() * 0.05) * strength
            ctx.setStrokeColor(dark ? CGColor(srgbRed: 0.45, green: 0.40, blue: 0.32, alpha: alpha)
                                    : CGColor(srgbRed: 1, green: 1, blue: 0.97, alpha: alpha * 1.6))
            ctx.setLineWidth(0.6 + r.unit() * 0.9)
            for ox in [-size, 0, size] {
                for oy in [-size, 0, size] {
                    ctx.move(to: CGPoint(x: start.x + ox, y: start.y + oy))
                    ctx.addQuadCurve(to: CGPoint(x: end.x + ox, y: end.y + oy), control: CGPoint(x: ctrl.x + ox, y: ctrl.y + oy))
                }
            }
            ctx.strokePath()
        }
    }

    /// A whole sheet, ready for ink: `ctx` maps paper points (y down) at `pixelsPerPoint`.
    static func sheetContext(_ tone: PaperTone, pageSize: CGSize, pixelsPerPoint: CGFloat, seed: UInt64) -> CGContext? {
        let w = Int((pageSize.width * pixelsPerPoint).rounded())
        let h = Int((pageSize.height * pixelsPerPoint).rounded())
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: pixelsPerPoint, y: -pixelsPerPoint)
        let page = CGRect(origin: .zero, size: pageSize)
        ctx.setFillColor(tone.color)
        ctx.fill(page)
        ctx.interpolationQuality = .high
        var r = Rand(seed)
        let offset = CGPoint(x: -r.unit() * Double(tilePoints), y: -r.unit() * Double(tilePoints))
        ctx.draw(tile(tone), in: CGRect(origin: offset, size: CGSize(width: tilePoints, height: tilePoints)), byTiling: true)
        drawSheetAge(tone, in: ctx, pageSize: pageSize, rand: &r)
        return ctx
    }

    /// Cloudiness across the sheet and, on older paper, browned edges and foxing.
    static func drawSheetAge(_ tone: PaperTone, in ctx: CGContext, pageSize: CGSize, rand r: inout Rand) {
        let wear = tone.wear
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        for _ in 0..<9 {
            let c = CGPoint(x: r.unit() * Double(pageSize.width), y: r.unit() * Double(pageSize.height))
            let radius = CGFloat(60 + r.unit() * 160)
            let lighter = r.unit() < 0.5
            let a = 0.035 * wear
            let col = lighter ? CGColor(srgbRed: 1, green: 1, blue: 0.98, alpha: a) : CGColor(srgbRed: 0.55, green: 0.47, blue: 0.33, alpha: a)
            let g = CGGradient(colorsSpace: space, colors: [col, col.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
        }
        guard tone != .white else { return }
        let edge = CGColor(srgbRed: 0.52, green: 0.40, blue: 0.22, alpha: tone == .aged ? 0.30 : 0.10)
        let mid = CGPoint(x: pageSize.width / 2, y: pageSize.height / 2)
        let g = CGGradient(colorsSpace: space, colors: [edge.copy(alpha: 0)!, edge.copy(alpha: 0)!, edge] as CFArray,
                           locations: [0, 0.62, 1])!
        ctx.saveGState()
        ctx.translateBy(x: mid.x, y: mid.y)
        ctx.scaleBy(x: 1, y: pageSize.height / pageSize.width)
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero,
                               endRadius: pageSize.width * 0.74, options: [.drawsAfterEndLocation])
        ctx.restoreGState()
        guard tone == .aged else { return }
        for _ in 0..<(3 + Int(r.unit() * 6)) {
            let c = CGPoint(x: r.unit() * Double(pageSize.width), y: r.unit() * Double(pageSize.height))
            let radius = CGFloat(1.5 + r.unit() * 5)
            let col = CGColor(srgbRed: 0.55, green: 0.36, blue: 0.16, alpha: 0.10 + r.unit() * 0.12)
            let fg = CGGradient(colorsSpace: space, colors: [col, col.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(fg, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
        }
    }
}
