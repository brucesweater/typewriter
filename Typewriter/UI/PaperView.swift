import UIKit

/// The sheet in the machine. Its coordinates are paper points; the controller scales and moves its layer.
/// Each typed line is its own layer, so a keystroke only redraws the line under the type guide.
final class PaperView: UIView {
    var format = PageFormat() { didSet { if format != oldValue { configure() } } }
    var tone: PaperTone = .cream { didSet { if tone != oldValue { applyTone() } } }

    private var lines: [Int: CALayer] = [:]
    private let edges = CAGradientLayer()
    private static let still: [String: CAAction] = [
        "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "frame": NSNull(),
        "onOrderIn": NSNull(), "onOrderOut": NSNull(), "sublayers": NSNull(), "hidden": NSNull(),
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.anchorPoint = .zero
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 2)
        edges.type = .radial
        edges.startPoint = CGPoint(x: 0.5, y: 0.5)
        edges.endPoint = CGPoint(x: 1.08, y: 1.08)
        edges.actions = Self.still
        layer.addSublayer(edges)
        configure()
        applyTone()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func configure() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.bounds = CGRect(origin: .zero, size: format.pageSize)
        layer.shadowPath = UIBezierPath(rect: layer.bounds).cgPath
        edges.frame = layer.bounds
        CATransaction.commit()
    }

    private func applyTone() {
        let tile = UIImage(cgImage: PaperTexture.tile(tone), scale: CGFloat(PaperTexture.tilePixels) / PaperTexture.tilePoints, orientation: .up)
        layer.backgroundColor = UIColor(patternImage: tile).cgColor
        let edge = UIColor(red: 0.52, green: 0.40, blue: 0.22, alpha: tone == .aged ? 0.3 : (tone == .cream ? 0.1 : 0))
        edges.colors = [edge.withAlphaComponent(0).cgColor, edge.withAlphaComponent(0).cgColor, edge.cgColor]
        edges.locations = [0, 0.62, 1]
    }

    func setLine(_ row: Int, image: CGImage?, rect: CGRect) {
        guard let image else {
            lines.removeValue(forKey: row)?.removeFromSuperlayer()
            return
        }
        let l: CALayer
        if let existing = lines[row] {
            l = existing
        } else {
            l = CALayer()
            l.actions = Self.still
            l.contentsGravity = .resize
            layer.insertSublayer(l, below: edges)
            lines[row] = l
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        l.frame = rect
        l.contents = image
        CATransaction.commit()
    }

    func removeAllLines() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lines.values.forEach { $0.removeFromSuperlayer() }
        lines.removeAll()
        CATransaction.commit()
    }
}

/// Buttons along the top, over the dim room.
final class TopBarView: UIView {
    let drawer = TopBarView.button("tray.full", L.t("稿件", "Manuscripts"))
    let newSheet = TopBarView.button("doc.badge.plus", L.t("新纸", "New sheet"))
    let sound = TopBarView.button("speaker.wave.2", L.t("声音", "Sound"))
    let print = TopBarView.button("printer", L.t("打印 PDF", "Print PDF"))
    let settings = TopBarView.button("gearshape", L.t("设置", "Settings"))
    let status = UILabel()
    private let fade = CAGradientLayer()

    static let cream = UIColor(red: 0.94, green: 0.90, blue: 0.82, alpha: 1)

    private static func button(_ symbol: String, _ label: String) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
        b.tintColor = cream
        b.accessibilityLabel = label
        return b
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        fade.colors = [UIColor(red: 0.08, green: 0.065, blue: 0.055, alpha: 0.96).cgColor,
                       UIColor(red: 0.08, green: 0.065, blue: 0.055, alpha: 0.75).cgColor,
                       UIColor(red: 0.08, green: 0.065, blue: 0.055, alpha: 0).cgColor]
        fade.locations = [0, 0.7, 1]
        layer.addSublayer(fade)
        status.font = UIFont(name: "Courier-Bold", size: 13)
        status.textColor = Self.cream.withAlphaComponent(0.7)
        status.textAlignment = .center
        status.adjustsFontSizeToFitWidth = true
        status.minimumScaleFactor = 0.7
        for v in [drawer, newSheet, sound, print, settings, status] as [UIView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSound(_ on: Bool) {
        sound.setImage(UIImage(systemName: on ? "speaker.wave.2" : "speaker.slash",
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fade.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height + 18)
        let y = safeAreaInsets.top
        let s: CGFloat = 44
        drawer.frame = CGRect(x: 6, y: y, width: s, height: s)
        newSheet.frame = CGRect(x: 6 + s, y: y, width: s, height: s)
        settings.frame = CGRect(x: bounds.width - 6 - s, y: y, width: s, height: s)
        print.frame = CGRect(x: bounds.width - 6 - 2 * s, y: y, width: s, height: s)
        sound.frame = CGRect(x: bounds.width - 6 - 3 * s, y: y, width: s, height: s)
        status.frame = CGRect(x: 6 + 2 * s, y: y, width: bounds.width - 12 - 5 * s, height: s)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let v = super.hitTest(point, with: event)
        return v === self || v === status ? nil : v
    }
}
