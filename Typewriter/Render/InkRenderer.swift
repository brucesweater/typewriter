import CoreGraphics
import CoreText
import Foundation

/// The typefaces: Courier for Latin type, a Song face for Chinese like the slugs of a Chinese typewriter.
enum TypeFonts {
    static let songti = "STSongti-SC-Regular"
    static let fallbackCJK = "PingFangSC-Regular"

    static func isInstalled(_ name: String) -> Bool {
        let f = CTFontCreateWithName(name as CFString, 12, nil)
        return CTFontCopyPostScriptName(f) as String == name
    }

    static var cjkName: String { isInstalled(songti) ? songti : fallbackCJK }

    /// Songti is an on-demand system font on iOS; ask for it once and report when it lands.
    static func requestSongti(_ done: @escaping @MainActor (Bool) -> Void) {
        if isInstalled(songti) { return }
        let desc = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: songti] as CFDictionary)
        CTFontDescriptorMatchFontDescriptorsWithProgressHandler([desc] as CFArray, nil) { state, _ in
            if state == .didFinish {
                let ok = isInstalled(songti)
                Task { @MainActor in done(ok) }
            }
            return true
        }
    }
}

/// Draws typed lines the way a manual machine prints them: every typebar a little out of true,
/// every impression its own weight, the ribbon's ink soaking into the paper and missing in places.
/// Used for the screen and for the PDF, so the two always match.
final class InkRenderer {
    let format: PageFormat
    let machineSeed: UInt32

    static let black = CGColor(srgbRed: 0.10, green: 0.095, blue: 0.115, alpha: 1)
    static let red = CGColor(srgbRed: 0.70, green: 0.12, blue: 0.10, alpha: 1)

    private struct Glyph {
        let line: CTLine
        let width: CGFloat
        let isColor: Bool
    }

    /// The fixed habits of one typebar on this machine.
    private struct Quirk {
        var dx: Double
        var dy: Double
        var rot: Double
        var weight: Double
    }

    private let latinFont: CTFont
    private let cjkFont: CTFont
    private var glyphs: [String: Glyph] = [:]
    private var quirks: [String: Quirk] = [:]
    private let lock = NSLock()

    init(format: PageFormat, machineSeed: UInt32) {
        self.format = format
        self.machineSeed = machineSeed
        latinFont = CTFontCreateWithName("Courier" as CFString, format.fontSize, nil)
        cjkFont = CTFontCreateWithName(TypeFonts.cjkName as CFString, format.fontSize * 1.08, nil)
    }

    var ascent: CGFloat { format.fontSize * 1.1 }
    var descent: CGFloat { format.fontSize * 0.55 }

    /// The area a line's ink can reach, in paper points.
    func inkBounds(_ strikes: [Strike], baseline: CGFloat) -> CGRect? {
        guard let first = strikes.map(\.col).min(), let last = strikes.map({ $0.col + $0.width }).max() else { return nil }
        let x0 = format.x(col: first) - format.cellWidth
        let x1 = format.x(col: last) + format.cellWidth
        return CGRect(x: x0, y: baseline - ascent, width: x1 - x0, height: ascent + descent)
    }

    /// Draws one line. `ctx` must map paper points (y down) to device space; `deviceScale` is device pixels per point.
    func draw(_ strikes: [Strike], baseline: CGFloat, in ctx: CGContext, deviceScale: CGFloat) {
        guard let bounds = inkBounds(strikes, baseline: baseline) else { return }
        ctx.saveGState()
        // The ink is built on its own transparent layer, so lightening it never bleaches the paper.
        ctx.clip(to: bounds)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.textMatrix = .identity
        for s in strikes.sorted(by: { $0.index < $1.index }) {
            drawStrike(s, baseline: baseline, in: ctx, deviceScale: deviceScale)
        }
        erode(bounds, seed: strikes[0].index, in: ctx)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// One line rendered on its own, for a layer on screen. Returns the image and where it sits on the page.
    func lineImage(_ strikes: [Strike], baseline: CGFloat, pixelsPerPoint: CGFloat) -> (CGImage, CGRect)? {
        guard let rect = inkBounds(strikes, baseline: baseline) else { return nil }
        let w = Int((rect.width * pixelsPerPoint).rounded(.up))
        let h = Int((rect.height * pixelsPerPoint).rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: pixelsPerPoint, y: -pixelsPerPoint)
        ctx.translateBy(x: -rect.minX, y: -rect.minY)
        draw(strikes, baseline: baseline, in: ctx, deviceScale: pixelsPerPoint)
        guard let image = ctx.makeImage() else { return nil }
        let size = CGSize(width: CGFloat(w) / pixelsPerPoint, height: CGFloat(h) / pixelsPerPoint)
        return (image, CGRect(origin: rect.origin, size: size))
    }

    // MARK: Strikes

    private func drawStrike(_ s: Strike, baseline: CGFloat, in ctx: CGContext, deviceScale: CGFloat) {
        let wide = s.width == 2
        let g = glyph(s.char, wide: wide)
        let q = quirk(s.char)
        var r = Rand(machineSeed, s.index)
        let fs = format.fontSize
        let k = Double(fs / 12)
        let cellW = format.cellWidth * CGFloat(s.width)

        let dx = CGFloat((q.dx + 0.10 * r.gauss()) * k)
        let dy = CGFloat((q.dy + 0.09 * r.gauss()) * k)
        let rot = CGFloat((q.rot + 0.22 * r.gauss()) * .pi / 180)
        var ink = q.weight * (0.84 + 0.16 * r.unit())
        if r.unit() < 0.05 { ink *= 0.74 }
        ink = min(1, max(0.5, ink))

        let x = format.x(col: s.col) + (cellW - g.width) / 2 + dx
        let y = baseline + dy + (wide ? fs * 0.07 : 0)
        let base = s.red ? Self.red : Self.black
        let color = base.copy(alpha: CGFloat(ink))!

        ctx.saveGState()
        ctx.translateBy(x: x + g.width / 2, y: y - fs * 0.3)
        ctx.rotate(by: rot)
        ctx.translateBy(x: -g.width / 2, y: fs * 0.3)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        if g.isColor {
            stamp(g, color: color, in: ctx)
        } else {
            ctx.setFillColor(color)
            ctx.setStrokeColor(color)
            ctx.setLineWidth(fs * CGFloat(0.02 + 0.02 * ink) * (wide ? 0.55 : 1))
            ctx.setLineJoin(.round)
            ctx.setTextDrawingMode(.fillStroke)
            ctx.setShadow(offset: .zero, blur: 0.45 * deviceScale * CGFloat(k), color: base.copy(alpha: CGFloat(0.5 * ink)))
            CTLineDraw(g.line, ctx)
        }
        ctx.restoreGState()

        // The typebar rarely lands flat: one side of the impression comes out lighter.
        if r.unit() < 0.75 {
            let cell = CGRect(x: format.x(col: s.col) - 1, y: baseline - fs * 0.95, width: cellW + 2, height: fs * 1.3)
            let a = r.unit() * 2 * .pi
            let strength = (0.10 + 0.40 * r.unit()) * (1.3 - q.weight)
            let mid = CGPoint(x: cell.midX, y: cell.midY)
            let d = CGPoint(x: cos(a) * Double(cell.width) * 0.55, y: sin(a) * Double(cell.height) * 0.55)
            ctx.saveGState()
            ctx.clip(to: cell)
            ctx.setBlendMode(.destinationOut)
            ctx.setAlpha(CGFloat(min(0.6, strength)))
            ctx.drawLinearGradient(Self.fade, start: CGPoint(x: mid.x - d.x, y: mid.y - d.y),
                                   end: CGPoint(x: mid.x + d.x, y: mid.y + d.y),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
        }
    }

    /// Color glyphs (emoji) have no ink of their own: print their shape as a rubber stamp would.
    private func stamp(_ g: Glyph, color: CGColor, in ctx: CGContext) {
        let fs = format.fontSize
        let px = 8
        let w = Int(g.width) * px + 2 * px, h = Int(fs * 1.5) * px
        var bytes = [UInt8](repeating: 255, count: w * h)
        let ok: Bool = bytes.withUnsafeMutableBytes { buf in
            guard let mc = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                     space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            mc.scaleBy(x: CGFloat(px), y: CGFloat(px))
            mc.textPosition = CGPoint(x: 1, y: fs * 0.4)
            CTLineDraw(g.line, mc)
            return true
        }
        guard ok else { return }
        for i in bytes.indices {
            let v = 1 - Double(bytes[i]) / 255
            bytes[i] = UInt8(min(255, max(0, (v * 1.7 - 0.05) * 255)))
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let mask = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return }
        let rect = CGRect(x: -1, y: -fs * 0.4, width: CGFloat(w) / CGFloat(px), height: CGFloat(h) / CGFloat(px))
        ctx.clip(to: rect, mask: mask)
        ctx.setFillColor(color)
        ctx.fill(rect)
    }

    /// Specks where the ribbon's ink missed the paper's tooth.
    private func erode(_ bounds: CGRect, seed: Int, in ctx: CGContext) {
        var r = Rand(machineSeed ^ 0xA5A5, seed)
        let tile = InkGrain.tilePoints
        ctx.saveGState()
        ctx.clip(to: bounds)
        ctx.setBlendMode(.destinationOut)
        ctx.setAlpha(0.85)
        let origin = CGPoint(x: bounds.minX - CGFloat(r.unit()) * tile, y: bounds.minY - CGFloat(r.unit()) * tile)
        ctx.draw(InkGrain.image, in: CGRect(origin: origin, size: CGSize(width: tile, height: tile)), byTiling: true)
        ctx.restoreGState()
    }

    private static let fade: CGGradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0), CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)] as CFArray,
        locations: [0, 1])!

    // MARK: Caches

    private func glyph(_ c: String, wide: Bool) -> Glyph {
        let key = wide ? "w" + c : c
        lock.lock()
        defer { lock.unlock() }
        if let g = glyphs[key] { return g }
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: wide ? cjkFont : latinFont,
            kCTForegroundColorFromContextAttributeName: true,
        ]
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, c as CFString, attrs as CFDictionary))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        var isColor = false
        if let run = (CTLineGetGlyphRuns(line) as? [CTRun])?.first,
           let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] {
            isColor = CTFontGetSymbolicTraits(font as! CTFont).contains(.traitColorGlyphs)
        }
        let g = Glyph(line: line, width: width, isColor: isColor)
        glyphs[key] = g
        return g
    }

    private func quirk(_ c: String) -> Quirk {
        lock.lock()
        defer { lock.unlock() }
        if let q = quirks[c] { return q }
        var r = Rand(UInt64(machineSeed) ^ stableHash(c))
        var q = Quirk(dx: 0.14 * r.gauss(), dy: 0.16 * r.gauss(), rot: 0.35 * r.gauss(), weight: 0.84 + 0.16 * r.unit())
        if r.unit() < 0.1 {
            q.dy += r.unit() < 0.5 ? -0.42 : 0.42
            q.rot += 0.6 * r.gauss()
        }
        if ".,;:'".contains(c) { q.weight = 1 }
        quirks[c] = q
        return q
    }
}

/// A seamless tile of the paper's tooth: where ink sits on the high fibers and misses the low ones.
enum InkGrain {
    static let size = 192
    /// The tile covers this many paper points, so the grain is the same on screen and in the PDF.
    static let tilePoints: CGFloat = 48

    static let image: CGImage = {
        let n = size
        var r = Rand(0x7E57)
        func lattice(_ cells: Int) -> [Double] { (0..<cells * cells).map { _ in r.unit() } }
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
        let fine = lattice(96), mid = lattice(48), coarse = lattice(6)
        var alpha = [UInt8](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                let speck = sample(fine, 96, x, y) * 0.65 + sample(mid, 48, x, y) * 0.35
                let wear = sample(coarse, 6, x, y)
                let threshold = 0.66 - 0.10 * wear
                var a = (speck - threshold) * 5
                a += (r.unit() - 0.5) * 0.18
                alpha[y * n + x] = UInt8(min(1, max(0, a)) * 255)
            }
        }
        var rgba = [UInt8](repeating: 0, count: n * n * 4)
        for i in 0..<(n * n) { rgba[i * 4 + 3] = alpha[i] }
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()
}
