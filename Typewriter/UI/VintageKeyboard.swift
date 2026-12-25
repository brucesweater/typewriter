import UIKit

/// Round glass keys with chrome rims, laid out like a phone keyboard so thumbs already know it.
/// Keys fire on touch-down, like a typebar that moves the moment you press.
final class VintageKeyboardView: UIView {
    enum Key: Equatable {
        case char(String, String)
        case shift, backspace, space, ret, globe
    }

    enum ShiftState { case off, once, lock }

    var onPress: ((Key) -> Void)?
    var shift: ShiftState = .off { didSet { if shift != oldValue { refreshShift() } } }
    var palette = MachineColor.seafoam.palette { didSet { restyle() } }
    /// Height used by the keys; the view may be taller to reach under the home indicator.
    var keysHeight: CGFloat = 230 { didSet { setNeedsLayout() } }

    private struct Slot {
        let key: Key
        let width: CGFloat
    }

    private var rows: [[Slot]] = []
    private var rowOffsets: [CGFloat] = [0, 0, 0.5, 0, 0]
    private var caps: [KeyCap] = []
    private var keyRects: [CGRect] = []
    private var rowOf: [Int] = []
    private var touchKeys: [UITouch: Int] = [:]
    private var repeatTimer: Timer?
    private var lastShiftTap: CFTimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        let digits = Array("1234567890").map(String.init)
        let shifted = ["!", "?", "\"", "'", "@", "%", "&", "(", ")", "-"]
        rows = [
            zip(digits, shifted).map { Slot(key: .char($0, $1), width: 1) },
            "qwertyuiop".map { Slot(key: .char(String($0), String($0).uppercased()), width: 1) },
            "asdfghjkl".map { Slot(key: .char(String($0), String($0).uppercased()), width: 1) },
            [Slot(key: .shift, width: 1.5)] + "zxcvbnm".map { Slot(key: .char(String($0), String($0).uppercased()), width: 1) }
                + [Slot(key: .backspace, width: 1.5)],
            [Slot(key: .globe, width: 1.3), Slot(key: .char(",", ";"), width: 1), Slot(key: .space, width: 4.4),
             Slot(key: .char(".", ":"), width: 1), Slot(key: .ret, width: 2.3)],
        ]
        for (r, row) in rows.enumerated() {
            for slot in row {
                let cap = KeyCap(key: slot.key)
                layer.addSublayer(cap)
                caps.append(cap)
                rowOf.append(r)
            }
        }
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let margin: CGFloat = 5
        let unit = (bounds.width - 2 * margin) / 10
        let top: CGFloat = 8
        let rowH = (keysHeight - top - 6) / CGFloat(rows.count)
        let d = min(unit, rowH) - 5
        keyRects = []
        var i = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (r, row) in rows.enumerated() {
            var x = margin + rowOffsets[r] * unit
            let y = top + CGFloat(r) * rowH
            for slot in row {
                let rect = CGRect(x: x, y: y, width: slot.width * unit, height: rowH)
                keyRects.append(rect)
                let cap = caps[i]
                let w = slot.width == 1 ? d : rect.width - 6
                cap.frame = CGRect(x: rect.midX - w / 2, y: rect.midY - d / 2, width: w, height: d)
                cap.layoutParts()
                x += rect.width
                i += 1
            }
        }
        CATransaction.commit()
    }

    private func restyle() {
        caps.forEach { $0.palette = palette }
        refreshShift()
    }

    private func refreshShift() {
        for cap in caps {
            cap.shifted = shift != .off
            if cap.key == .shift { cap.shiftState = shift }
        }
    }

    /// What a character key types right now.
    func resolve(_ key: Key) -> String? {
        guard case let .char(normal, upper) = key else { return nil }
        return shift == .off ? normal : upper
    }

    // MARK: Touches

    private func keyIndex(at p: CGPoint) -> Int? {
        guard !keyRects.isEmpty, p.y >= 0 else { return nil }
        var best: Int?
        var bestD = CGFloat.greatestFiniteMagnitude
        for (i, r) in keyRects.enumerated() {
            let dx = max(r.minX - p.x, 0, p.x - r.maxX)
            let dy = max(r.minY - p.y, 0, p.y - r.maxY)
            let dist = dx * dx + dy * dy * 1.5
            if dist < bestD {
                bestD = dist
                best = i
            }
        }
        return bestD < 900 ? best : nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let i = keyIndex(at: t.location(in: self)) else { continue }
            touchKeys[t] = i
            caps[i].pressed = true
            fire(caps[i].key)
            if caps[i].key == .backspace || caps[i].key == .space { startRepeat(caps[i].key) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        release(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        release(touches)
    }

    private func release(_ touches: Set<UITouch>) {
        for t in touches {
            guard let i = touchKeys.removeValue(forKey: t) else { continue }
            if !touchKeys.values.contains(i) { caps[i].pressed = false }
            if caps[i].key == .backspace || caps[i].key == .space { stopRepeat() }
        }
    }

    private func fire(_ key: Key) {
        if key == .shift {
            let now = CACurrentMediaTime()
            if shift == .lock {
                shift = .off
            } else if now - lastShiftTap < 0.35 {
                shift = .lock
            } else {
                shift = shift == .off ? .once : .off
            }
            lastShiftTap = now
        }
        onPress?(key)
    }

    private func startRepeat(_ key: Key) {
        stopRepeat()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { [weak self] _ in
                self?.onPress?(key)
            }
        }
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    /// Lights a key as if pressed, for keystrokes that came from elsewhere (autotype, hardware keyboard).
    func flash(_ text: String) {
        guard let cap = caps.first(where: {
            if case let .char(a, b) = $0.key { return a == text || b == text }
            return (text == " " && $0.key == .space) || (text == "\n" && $0.key == .ret)
        }) else { return }
        cap.pressed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { cap.pressed = false }
    }
}

/// One key: chrome rim, domed glass top, legend.
private final class KeyCap: CALayer {
    let key: VintageKeyboardView.Key
    var palette = MachineColor.seafoam.palette { didSet { style() } }
    var shifted = false { didSet { if shifted != oldValue { updateLegend() } } }
    var shiftState: VintageKeyboardView.ShiftState = .off { didSet { updateLegend() } }
    var pressed = false { didSet { if pressed != oldValue { press() } } }

    private let rim = CAGradientLayer()
    private let top = CAGradientLayer()
    private let gloss = CAGradientLayer()
    private let legend = CATextLayer()
    private let sub = CATextLayer()
    private let icon = CALayer()

    init(key: VintageKeyboardView.Key) {
        self.key = key
        super.init()
        for l in [rim, top, gloss] { addSublayer(l) }
        addSublayer(legend)
        addSublayer(sub)
        addSublayer(icon)
        for t in [legend, sub] {
            t.alignmentMode = .center
            t.contentsScale = UIScreen.main.scale
        }
        icon.contentsGravity = .resizeAspect
        shadowColor = UIColor.black.cgColor
        shadowOpacity = 0.55
        shadowRadius = 1.8
        shadowOffset = CGSize(width: 0, height: 2.6)
        rim.startPoint = CGPoint(x: 0.3, y: 0)
        rim.endPoint = CGPoint(x: 0.7, y: 1)
        top.startPoint = CGPoint(x: 0.5, y: 0)
        top.endPoint = CGPoint(x: 0.5, y: 1)
        gloss.startPoint = CGPoint(x: 0.5, y: 0)
        gloss.endPoint = CGPoint(x: 0.5, y: 1)
        gloss.colors = [UIColor(white: 1, alpha: 0.28).cgColor, UIColor(white: 1, alpha: 0).cgColor]
        style()
    }

    override init(layer: Any) {
        let other = layer as! KeyCap
        key = other.key
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var isBar: Bool { key == .space }

    func layoutParts() {
        let b = bounds
        let r = min(b.width, b.height) / 2
        rim.frame = b
        rim.cornerRadius = r
        let inset: CGFloat = isBar ? 0 : 2.6
        top.frame = b.insetBy(dx: inset, dy: inset)
        top.cornerRadius = r - inset
        gloss.frame = CGRect(x: top.frame.minX + top.frame.width * 0.18, y: top.frame.minY + 1.5,
                             width: top.frame.width * 0.64, height: top.frame.height * 0.42)
        gloss.cornerRadius = gloss.frame.height / 2
        shadowPath = UIBezierPath(roundedRect: b, cornerRadius: r).cgPath
        updateLegend()
    }

    private func style() {
        rim.colors = [UIColor(white: 0.97, alpha: 1).cgColor, UIColor(white: 0.62, alpha: 1).cgColor,
                      UIColor(white: 0.88, alpha: 1).cgColor, UIColor(white: 0.45, alpha: 1).cgColor]
        rim.locations = [0, 0.45, 0.7, 1]
        if isBar {
            top.colors = [UIColor(white: 0.96, alpha: 1).cgColor, UIColor(white: 0.74, alpha: 1).cgColor, UIColor(white: 0.58, alpha: 1).cgColor]
            gloss.isHidden = true
        } else {
            top.colors = [palette.keyTopLight.cgColor, palette.keyTop.cgColor, palette.keyTop.cgColor]
            top.locations = [0, 0.55, 1]
        }
        updateLegend()
    }

    private func updateLegend() {
        let h = bounds.height
        guard h > 0 else { return }
        let color = palette.legend.cgColor
        legend.foregroundColor = color
        sub.foregroundColor = color
        legend.isHidden = true
        sub.isHidden = true
        icon.isHidden = true
        switch key {
        case let .char(normal, upper):
            let isDigitRow = normal.first?.isNumber == true
            let isLetter = normal.first?.isLetter == true
            let text = isLetter ? upper : normal
            let size = h * (isLetter ? 0.44 : 0.46)
            setText(legend, text, size: size, y: isDigitRow ? h * 0.36 : (h - size * 1.22) / 2)
            if !isLetter {
                setText(sub, upper, size: h * 0.27, y: isDigitRow ? h * 0.11 : h * 0.06)
                sub.isHidden = isDigitRow ? false : true
                sub.opacity = shifted ? 1 : 0.6
                legend.opacity = shifted && isDigitRow ? 0.6 : 1
                if !isDigitRow && shifted { legend.string = upper }
            }
        case .shift:
            setIcon(shiftState == .lock ? "capslock.fill" : (shiftState == .once ? "shift.fill" : "shift"))
        case .backspace:
            setIcon("delete.left")
        case .ret:
            setIcon("return")
        case .globe:
            if L.zh {
                setText(legend, "中", size: h * 0.42, y: (h - h * 0.42 * 1.25) / 2, font: "PingFangSC-Semibold")
            } else {
                setIcon("globe")
            }
        case .space:
            break
        }
    }

    private func setText(_ t: CATextLayer, _ s: String, size: CGFloat, y: CGFloat, font: String = "Futura-Medium") {
        t.isHidden = false
        t.string = s
        t.font = UIFont(name: font, size: size) ?? UIFont.systemFont(ofSize: size)
        t.fontSize = size
        t.frame = CGRect(x: 0, y: y, width: bounds.width, height: size * 1.3)
    }

    private func setIcon(_ name: String) {
        let h = bounds.height
        let cfg = UIImage.SymbolConfiguration(pointSize: h * 0.36, weight: .semibold)
        guard let img = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(palette.legend, renderingMode: .alwaysOriginal) else { return }
        let r = UIGraphicsImageRenderer(size: img.size)
        icon.contents = r.image { _ in img.draw(at: .zero) }.cgImage
        icon.contentsScale = UIScreen.main.scale
        let s = img.size
        icon.frame = CGRect(x: (bounds.width - s.width) / 2, y: (h - s.height) / 2, width: s.width, height: s.height)
        icon.isHidden = false
    }

    private func press() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(pressed ? 0.03 : 0.09)
        transform = pressed ? CATransform3DConcat(CATransform3DMakeScale(0.93, 0.93, 1), CATransform3DMakeTranslation(0, 2, 0)) : CATransform3DIdentity
        shadowOffset = CGSize(width: 0, height: pressed ? 0.8 : 2.6)
        shadowRadius = pressed ? 1 : 1.8
        CATransaction.commit()
    }
}
