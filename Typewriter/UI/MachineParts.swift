import UIKit

struct MachinePalette {
    let enamel: UIColor
    let enamelLight: UIColor
    let enamelDark: UIColor
    let keyTop: UIColor
    let keyTopLight: UIColor
    let legend: UIColor
    let trim: UIColor
}

private func hex(_ v: UInt32, _ a: CGFloat = 1) -> UIColor {
    UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

extension MachineColor {
    var palette: MachinePalette {
        switch self {
        case .seafoam:
            return MachinePalette(enamel: hex(0x86B3A8), enamelLight: hex(0xADD2C8), enamelDark: hex(0x4F7D73),
                                  keyTop: hex(0x1A1A1B), keyTopLight: hex(0x3C3C3E), legend: hex(0xF2ECDD), trim: hex(0xEDE6D3))
        case .black:
            return MachinePalette(enamel: hex(0x1F1E21), enamelLight: hex(0x3E3C42), enamelDark: hex(0x0A0A0B),
                                  keyTop: hex(0x161617), keyTopLight: hex(0x38383A), legend: hex(0xEFE7D4), trim: hex(0xC9A65B))
        case .cherry:
            return MachinePalette(enamel: hex(0x952D2B), enamelLight: hex(0xC0514A), enamelDark: hex(0x5A1716),
                                  keyTop: hex(0x1A1717), keyTopLight: hex(0x3D3634), legend: hex(0xF3EADB), trim: hex(0xF0E3CC))
        case .ivory:
            return MachinePalette(enamel: hex(0xE6DAC3), enamelLight: hex(0xF7F0E1), enamelDark: hex(0xB9AA8E),
                                  keyTop: hex(0xD6C9AF), keyTopLight: hex(0xF4ECDB), legend: hex(0x2C2620), trim: hex(0x8C7B5D))
        case .navy:
            return MachinePalette(enamel: hex(0x25395A), enamelLight: hex(0x41618C), enamelDark: hex(0x121E33),
                                  keyTop: hex(0x18191C), keyTopLight: hex(0x3A3C42), legend: hex(0xEEE8DA), trim: hex(0xC9CED6))
        }
    }
}

enum Chrome {
    static let light = hex(0xF4F3F0)
    static let mid = hex(0xB9B8B4)
    static let dark = hex(0x6E6D69)

    /// A polished bar lit from above.
    static func fill(_ ctx: CGContext, _ rect: CGRect, vertical: Bool = true) {
        let colors = [hex(0xFBFAF7).cgColor, hex(0xC9C8C3).cgColor, hex(0x84837E).cgColor, hex(0xDCDBD6).cgColor, hex(0x9C9B96).cgColor]
        let g = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 0.3, 0.55, 0.8, 1])!
        ctx.saveGState()
        ctx.clip(to: rect)
        let end = vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.minY)
        ctx.drawLinearGradient(g, start: rect.origin, end: end, options: [])
        ctx.restoreGState()
    }
}

/// The dim room behind the paper, warmed by a desk lamp.
final class BackdropView: UIView {
    private let glow = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = hex(0x15110E)
        glow.type = .radial
        glow.colors = [hex(0x6B5038, 0.55).cgColor, hex(0x3A2B1F, 0.25).cgColor, UIColor.clear.cgColor]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.2)
        glow.endPoint = CGPoint(x: 1.25, y: 1.0)
        layer.addSublayer(glow)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        glow.frame = bounds
    }
}

/// The rubber roller the paper wraps around, with its knobs. Moves with the carriage.
final class PlatenView: UIView {
    var zoom: CGFloat = 1.3 { didSet { if zoom != oldValue { setNeedsDisplay() } } }
    var pageWidth: CGFloat = 595 { didSet { setNeedsDisplay() } }

    /// Rubber beyond each edge of the paper, in paper points.
    static let overhang: CGFloat = 22
    static let collar: CGFloat = 8
    static let knob: CGFloat = 30
    static let height: CGFloat = 62
    static let rubberTop: CGFloat = 12
    static let rubberHeight: CGFloat = 40

    var rubberWidth: CGFloat { (pageWidth + 2 * Self.overhang) * zoom }
    var totalWidth: CGFloat { rubberWidth + 2 * (Self.collar + Self.knob) }
    /// Where the paper's left edge sits, from this view's left edge.
    var paperInset: CGFloat { Self.knob + Self.collar + Self.overhang * zoom }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        layer.anchorPoint = .zero
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let rubber = CGRect(x: Self.knob + Self.collar, y: Self.rubberTop, width: w - 2 * (Self.knob + Self.collar), height: Self.rubberHeight)
        let rg = CGGradient(colorsSpace: nil, colors: [hex(0x060606).cgColor, hex(0x2E2D2C).cgColor, hex(0x151514).cgColor, hex(0x040404).cgColor] as CFArray,
                            locations: [0, 0.3, 0.55, 1])!
        ctx.saveGState()
        ctx.clip(to: rubber)
        ctx.drawLinearGradient(rg, start: CGPoint(x: 0, y: rubber.minY), end: CGPoint(x: 0, y: rubber.maxY), options: [])
        ctx.restoreGState()

        for x in [Self.knob, w - Self.knob - Self.collar] {
            Chrome.fill(ctx, CGRect(x: x, y: Self.rubberTop - 3, width: Self.collar, height: Self.rubberHeight + 6))
        }
        for x in [CGFloat(0), w - Self.knob] {
            let r = CGRect(x: x, y: 0, width: Self.knob, height: Self.height)
            let path = UIBezierPath(roundedRect: r, cornerRadius: 9)
            ctx.saveGState()
            ctx.addPath(path.cgPath)
            ctx.clip()
            let kg = CGGradient(colorsSpace: nil, colors: [hex(0x47443F).cgColor, hex(0x1C1B19).cgColor, hex(0x0B0B0A).cgColor, hex(0x26241F).cgColor] as CFArray,
                                locations: [0, 0.35, 0.8, 1])!
            ctx.drawLinearGradient(kg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: Self.height), options: [])
            ctx.setStrokeColor(UIColor(white: 1, alpha: 0.07).cgColor)
            ctx.setLineWidth(1)
            var lx = x + 3
            while lx < x + Self.knob - 2 {
                ctx.move(to: CGPoint(x: lx, y: 2))
                ctx.addLine(to: CGPoint(x: lx, y: Self.height - 2))
                lx += 3.2
            }
            ctx.strokePath()
            ctx.restoreGState()
        }
    }
}

/// The chrome scale on the front of the carriage: one tick per column, the margin stops and the bell mark.
final class ScaleView: UIView {
    var format = PageFormat() { didSet { setNeedsDisplay() } }
    var zoom: CGFloat = 1.3 { didSet { if zoom != oldValue { setNeedsDisplay() } } }
    static let height: CGFloat = 16

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        layer.anchorPoint = .zero
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let h = bounds.height
        Chrome.fill(ctx, bounds)
        ctx.setFillColor(UIColor(white: 0, alpha: 0.35).cgColor)
        ctx.fill(CGRect(x: 0, y: h - 1, width: bounds.width, height: 1))

        let f = format
        let ink = hex(0x2A2825).cgColor
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(0.7)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "Futura-Medium", size: 7) ?? .systemFont(ofSize: 7),
            .foregroundColor: hex(0x2A2825),
        ]
        for col in -8...(f.columns + 8) {
            let x = (f.x(col: col) + f.cellWidth / 2) * zoom
            guard x > 0, x < bounds.width else { continue }
            let len: CGFloat = col % 10 == 0 ? 6 : (col % 5 == 0 ? 4.5 : 2.5)
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x, y: len))
            if col % 10 == 0 && col >= 0 {
                let s = NSAttributedString(string: "\(col)", attributes: attrs)
                let size = s.size()
                s.draw(at: CGPoint(x: x - size.width / 2, y: h - size.height - 1))
            }
        }
        ctx.strokePath()

        // Margin stops.
        ctx.setFillColor(hex(0x1E1D1B).cgColor)
        for x in [f.x(col: 0) * zoom, f.x(col: f.columns) * zoom] {
            ctx.fill(CGRect(x: x - 1.5, y: 0, width: 3, height: h - 1))
        }
        // The bell mark.
        let bx = (f.x(col: f.bellColumn) + f.cellWidth / 2) * zoom
        ctx.setFillColor(hex(0xB3261E).cgColor)
        ctx.fillEllipse(in: CGRect(x: bx - 2.5, y: h - 7, width: 5, height: 5))
    }
}

/// The type guide: the little chrome fork the typebars strike through.
final class TypeGuideView: UIView {
    var gap: CGFloat = 10 { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        isUserInteractionEnabled = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.45
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: 1.5)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        let p = UIBezierPath()
        let g = gap / 2
        p.move(to: CGPoint(x: 0, y: 4))
        p.addLine(to: CGPoint(x: w / 2 - g - 2, y: 0))
        p.addLine(to: CGPoint(x: w / 2 - g, y: 0))
        p.addLine(to: CGPoint(x: w / 2 - g, y: 7))
        p.addLine(to: CGPoint(x: w / 2 + g, y: 7))
        p.addLine(to: CGPoint(x: w / 2 + g, y: 0))
        p.addLine(to: CGPoint(x: w / 2 + g + 2, y: 0))
        p.addLine(to: CGPoint(x: w, y: 4))
        p.addLine(to: CGPoint(x: w - 4, y: h))
        p.addLine(to: CGPoint(x: 4, y: h))
        p.close()
        ctx.saveGState()
        ctx.addPath(p.cgPath)
        ctx.clip()
        Chrome.fill(ctx, CGRect(x: 0, y: 0, width: w, height: h), vertical: false)
        ctx.restoreGState()
        ctx.setFillColor(UIColor(white: 0.15, alpha: 0.6).cgColor)
        for x in [w * 0.25, w * 0.75] {
            ctx.fillEllipse(in: CGRect(x: x - 1.6, y: h - 8, width: 3.2, height: 3.2))
        }
    }
}

/// The two-color ribbon, running from spool to spool through the vibrator that lifts it at each strike.
final class RibbonView: UIView {
    private let black = CAShapeLayer()
    private let red = CAShapeLayer()
    private let holder = CAShapeLayer()
    var left = CGPoint.zero
    var right = CGPoint.zero
    var strike = CGPoint.zero
    /// Height of a typed letter on screen.
    var letter: CGFloat = 15

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for (l, c) in [(black, hex(0x141414)), (red, hex(0x9E2620))] {
            l.fillColor = nil
            l.strokeColor = c.cgColor
            l.lineWidth = 4.2
            l.lineCap = .butt
            layer.addSublayer(l)
        }
        holder.fillColor = nil
        holder.strokeColor = Chrome.mid.cgColor
        holder.lineWidth = 1.6
        holder.shadowColor = UIColor.black.cgColor
        holder.shadowOpacity = 0.4
        holder.shadowRadius = 1
        holder.shadowOffset = CGSize(width: 0, height: 1)
        layer.addSublayer(holder)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var restY: CGFloat { strike.y + 12 }

    private func path(_ y: CGFloat, _ offset: CGFloat) -> CGPath {
        let half: CGFloat = 16
        let p = UIBezierPath()
        p.move(to: CGPoint(x: left.x, y: left.y + offset))
        p.addCurve(to: CGPoint(x: strike.x - half, y: y + offset),
                   controlPoint1: CGPoint(x: left.x + 30, y: left.y + offset - 10),
                   controlPoint2: CGPoint(x: strike.x - half - 50, y: y + offset))
        p.addLine(to: CGPoint(x: strike.x + half, y: y + offset))
        p.addCurve(to: CGPoint(x: right.x, y: right.y + offset),
                   controlPoint1: CGPoint(x: strike.x + half + 50, y: y + offset),
                   controlPoint2: CGPoint(x: right.x - 30, y: right.y + offset - 10))
        return p.cgPath
    }

    private func holderPath(_ y: CGFloat) -> CGPath {
        let p = UIBezierPath()
        for dx in [-19.0, 19.0] {
            p.move(to: CGPoint(x: strike.x + dx, y: y - 7))
            p.addLine(to: CGPoint(x: strike.x + dx, y: y + 9))
        }
        p.move(to: CGPoint(x: strike.x - 19, y: y + 9))
        p.addLine(to: CGPoint(x: strike.x + 19, y: y + 9))
        return p.cgPath
    }

    func layoutRest() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        black.path = path(restY, -2.1)
        red.path = path(restY, 2.1)
        holder.path = holderPath(restY)
        CATransaction.commit()
    }

    /// The vibrator jumps up so the chosen half of the ribbon is between the typeface and the paper.
    func lift(red useRed: Bool) {
        let center = strike.y - letter * 0.32
        let y = useRed ? center - 2.1 : center + 2.1
        for (l, offset) in [(black, -2.1), (red, 2.1)] {
            let a = CAKeyframeAnimation(keyPath: "path")
            a.values = [path(restY, offset), path(y, offset), path(y, offset), path(restY, offset)]
            a.keyTimes = [0, 0.25, 0.45, 1]
            a.duration = 0.13
            l.add(a, forKey: "lift")
        }
        let h = CAKeyframeAnimation(keyPath: "path")
        h.values = [holderPath(restY), holderPath(y), holderPath(y), holderPath(restY)]
        h.keyTimes = [0, 0.25, 0.45, 1]
        h.duration = 0.13
        holder.add(h, forKey: "lift")
    }
}

/// The machine's front: enamel cover, the typebar basket, the ribbon spools and the scale pointer.
final class BodyView: UIView {
    var palette = MachineColor.seafoam.palette { didSet { setNeedsDisplay() } }
    var strikeX: CGFloat = 200 { didSet { setNeedsDisplay() } }
    var compact = false { didSet { setNeedsDisplay(); layoutSpools() } }
    let spoolLeft = CAShapeLayer()
    let spoolRight = CAShapeLayer()
    private var spoolAngle: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        for s in [spoolLeft, spoolRight] {
            s.fillColor = nil
            s.strokeColor = Chrome.light.cgColor
            s.lineWidth = 2
            s.lineCap = .round
            layer.addSublayer(s)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    var spoolRadius: CGFloat { compact ? 17 : 23 }
    var spoolCenters: (CGPoint, CGPoint) {
        let y = compact ? 16 : min(44, basketDepth * 0.5 + 4)
        return (CGPoint(x: 36, y: y), CGPoint(x: bounds.width - 36, y: y))
    }

    /// How deep the typebar basket reaches into the body.
    var basketDepth: CGFloat = 80

    var basket: CGRect {
        let rx = max(60, min(strikeX, bounds.width - strikeX) - 66)
        let ry = basketDepth + 18
        return CGRect(x: strikeX - rx, y: -18 - ry, width: rx * 2, height: ry * 2)
    }

    /// Pivot and resting end of typebar `i` of `count`, in this view's coordinates.
    func typebar(_ i: Int, of count: Int) -> (pivot: CGPoint, rest: CGPoint) {
        let b = basket
        let c = CGPoint(x: b.midX, y: b.midY)
        let rx = b.width / 2, ry = b.height / 2
        let t = 0.12 + 0.76 * CGFloat(i) / CGFloat(max(1, count - 1))
        let a = CGFloat.pi * (1 - t)
        let u = CGPoint(x: cos(a), y: sin(a))
        return (CGPoint(x: c.x + rx * 0.45 * u.x, y: c.y + ry * 0.45 * u.y),
                CGPoint(x: c.x + rx * 0.93 * u.x, y: c.y + ry * 0.93 * u.y))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutSpools()
    }

    private func layoutSpools() {
        let (l, r) = spoolCenters
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (s, c) in [(spoolLeft, l), (spoolRight, r)] {
            s.bounds = CGRect(x: -spoolRadius, y: -spoolRadius, width: spoolRadius * 2, height: spoolRadius * 2)
            s.position = c
            let p = UIBezierPath()
            for k in 0..<3 {
                let a = CGFloat(k) * 2 * .pi / 3
                p.move(to: CGPoint(x: cos(a) * 3, y: sin(a) * 3))
                p.addLine(to: CGPoint(x: cos(a) * spoolRadius * 0.42, y: sin(a) * spoolRadius * 0.42))
            }
            s.path = p.cgPath
        }
        CATransaction.commit()
    }

    /// Each strike winds the ribbon on a little.
    func advanceSpools() {
        spoolAngle += 0.09
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.08)
        spoolLeft.setAffineTransform(CGAffineTransform(rotationAngle: -spoolAngle))
        spoolRight.setAffineTransform(CGAffineTransform(rotationAngle: spoolAngle))
        CATransaction.commit()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        let pal = palette

        // Enamel cover with a softly domed top edge.
        let cover = UIBezierPath()
        cover.move(to: CGPoint(x: 0, y: 8))
        cover.addQuadCurve(to: CGPoint(x: w, y: 8), controlPoint: CGPoint(x: w / 2, y: -5))
        cover.addLine(to: CGPoint(x: w, y: h))
        cover.addLine(to: CGPoint(x: 0, y: h))
        cover.close()
        ctx.saveGState()
        ctx.addPath(cover.cgPath)
        ctx.clip()
        let eg = CGGradient(colorsSpace: nil, colors: [pal.enamelLight.cgColor, pal.enamel.cgColor, pal.enamelDark.cgColor] as CFArray,
                            locations: [0, 0.22, 1])!
        ctx.drawLinearGradient(eg, start: .zero, end: CGPoint(x: 0, y: max(h, 120)), options: [.drawsAfterEndLocation])
        // Shadow cast by the carriage scale.
        let sg = CGGradient(colorsSpace: nil, colors: [UIColor(white: 0, alpha: 0.35).cgColor, UIColor.clear.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(sg, start: .zero, end: CGPoint(x: 0, y: 12), options: [])

        if !compact {
            // The basket, with its fan of resting typebars.
            let b = basket
            let bowl = UIBezierPath(ovalIn: b)
            ctx.saveGState()
            ctx.addPath(bowl.cgPath)
            ctx.clip()
            let bg = CGGradient(colorsSpace: nil, colors: [hex(0x050505).cgColor, hex(0x1E1D1C).cgColor] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: b.maxY - b.height / 2), options: [.drawsAfterEndLocation])
            ctx.setLineCap(.round)
            let count = 38
            for i in 0..<count {
                let (p, q) = typebar(i, of: count)
                ctx.setStrokeColor(UIColor(white: 0, alpha: 0.6).cgColor)
                ctx.setLineWidth(2.4)
                ctx.move(to: CGPoint(x: p.x + 0.8, y: p.y + 1))
                ctx.addLine(to: CGPoint(x: q.x + 0.8, y: q.y + 1))
                ctx.strokePath()
                ctx.setStrokeColor(UIColor(white: 0.78, alpha: 0.85).cgColor)
                ctx.setLineWidth(1.3)
                ctx.move(to: p)
                ctx.addLine(to: q)
                ctx.strokePath()
            }
            ctx.restoreGState()
            ctx.setStrokeColor(pal.trim.withAlphaComponent(0.8).cgColor)
            ctx.setLineWidth(1.2)
            ctx.addPath(bowl.cgPath)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Trim along the top edge.
        let edge = UIBezierPath()
        edge.move(to: CGPoint(x: 0, y: 8.5))
        edge.addQuadCurve(to: CGPoint(x: w, y: 8.5), controlPoint: CGPoint(x: w / 2, y: -4.5))
        ctx.setStrokeColor(pal.trim.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1.2)
        ctx.addPath(edge.cgPath)
        ctx.strokePath()

        // Spools: a chrome cup with the ribbon wound inside.
        let (l, r) = spoolCenters
        for c in [l, r] {
            let rr = spoolRadius
            ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: UIColor(white: 0, alpha: 0.5).cgColor)
            ctx.setFillColor(Chrome.mid.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
            ctx.setShadow(offset: .zero, blur: 0)
            let cg = CGGradient(colorsSpace: nil, colors: [Chrome.light.cgColor, Chrome.dark.cgColor] as CFArray, locations: [0, 1])!
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
            ctx.clip()
            ctx.drawLinearGradient(cg, start: CGPoint(x: c.x, y: c.y - rr), end: CGPoint(x: c.x, y: c.y + rr), options: [])
            ctx.restoreGState()
            let ink = rr * 0.82
            ctx.setFillColor(hex(0x161515).cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - ink, y: c.y - ink, width: ink * 2, height: ink * 2))
            ctx.setStrokeColor(hex(0x7E2420, 0.8).cgColor)
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: CGRect(x: c.x - ink + 1, y: c.y - ink + 1, width: ink * 2 - 2, height: ink * 2 - 2))
            ctx.setStrokeColor(UIColor(white: 1, alpha: 0.06).cgColor)
            for k in stride(from: rr * 0.5, to: ink, by: 2.2) {
                ctx.strokeEllipse(in: CGRect(x: c.x - k, y: c.y - k, width: k * 2, height: k * 2))
            }
            ctx.setFillColor(Chrome.light.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - rr * 0.48, y: c.y - rr * 0.48, width: rr * 0.96, height: rr * 0.96))
            ctx.setFillColor(Chrome.dark.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
        }

        // The pointer that reads the carriage scale.
        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: strikeX - 5, y: 1))
        tri.addLine(to: CGPoint(x: strikeX + 5, y: 1))
        tri.addLine(to: CGPoint(x: strikeX, y: -6))
        tri.close()
        ctx.setFillColor(hex(0xB3261E).cgColor)
        ctx.addPath(tri.cgPath)
        ctx.fillPath()
    }
}

/// Pinyin being composed, shown on a slip of paper above the strike point.
final class CompositionLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = UIFont(name: "Courier-Bold", size: 16)
        textColor = hex(0x2A2622)
        backgroundColor = hex(0xF4EEDF)
        textAlignment = .center
        layer.cornerRadius = 3
        layer.masksToBounds = true
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + 16, height: s.height + 8)
    }
}
