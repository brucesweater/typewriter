import Combine
import UIKit

/// The machine on screen. The paper and platen ride on a carriage that jumps left one space per
/// keystroke and races home on return; the type guide, ribbon and keys stay put, the way they do
/// on a real typewriter.
final class TypewriterViewController: UIViewController, UITextViewDelegate {
    private let store: Store
    private let onAction: (MachineAction) -> Void
    private var bag = Set<AnyCancellable>()
    private var settings: AppSettings

    // Parts, back to front.
    private let backdrop = BackdropView()
    private let platen = PlatenView()
    private let paperClip = UIView()
    private let paper = PaperView()
    private let curveShade = CAGradientLayer()
    private let scale = ScaleView()
    private let machineBody = BodyView()
    private let ribbon = RibbonView()
    private let typeGuide = TypeGuideView()
    private let typebar = CAShapeLayer()
    private let keyboard = VintageKeyboardView()
    private let ribbonLever = UIButton(type: .custom)
    private let keysButton = UIButton(type: .system)
    private let composition = CompositionLabel()
    private let hint = UILabel()
    private let topBar = TopBarView()
    private let sink = InputSink()
    private let guideProbe = UIView()
    private let silentInput = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 0))

    // Geometry, in screen points.
    private var zoom: CGFloat
    private var strikeX: CGFloat = 0
    private var baselineY: CGFloat = 0
    private var paperBottom: CGFloat = 0
    private var bodyTop: CGFloat = 0
    private var keyboardTop: CGFloat = 0
    private var readOffset = CGPoint.zero
    private var overview = false
    private var geometryKey = ""
    private var panStart = CGPoint.zero
    private var pinchStart: CGFloat = 1

    // What the paper shows.
    private var shownPage = -1
    private var shownRows: [[Strike]] = []
    private var renderGeneration = 0
    private var renderedScale: CGFloat = 0
    private var paging = false
    private var pageToken = 0
    private let renderQueue = DispatchQueue(label: "typewriter.ink", qos: .userInitiated)

    // Input.
    private var mirror = ""
    private var marked = ""
    private var pending: [String] = []
    private var drainTimer: Timer?
    private var autoShifted = false
    private static let backspaceToken = "\u{8}"
    private var didAppear = false

    private var format: PageFormat { store.layout.format }

    init(store: Store, onAction: @escaping (MachineAction) -> Void) {
        self.store = store
        self.onAction = onAction
        settings = store.settings
        zoom = CGFloat(store.settings.zoom)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    // MARK: Setup

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        view.addSubview(backdrop)
        view.addSubview(platen)
        paperClip.clipsToBounds = true
        view.addSubview(paperClip)
        paperClip.addSubview(paper)
        curveShade.colors = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.42).cgColor]
        curveShade.actions = ["position": NSNull(), "bounds": NSNull(), "frame": NSNull()]
        paperClip.layer.addSublayer(curveShade)
        view.addSubview(scale)
        view.addSubview(machineBody)
        view.addSubview(ribbon)
        view.addSubview(typeGuide)
        typebar.strokeColor = UIColor(white: 0.92, alpha: 1).cgColor
        typebar.lineWidth = 2.6
        typebar.lineCap = .round
        typebar.fillColor = nil
        typebar.opacity = 0
        typebar.shadowColor = UIColor.black.cgColor
        typebar.shadowOpacity = 0.5
        typebar.shadowRadius = 1.5
        view.layer.addSublayer(typebar)
        view.addSubview(keyboard)
        view.addSubview(ribbonLever)
        view.addSubview(keysButton)
        view.addSubview(composition)
        hint.text = L.t("轻点圆键开始打字\n想打中文，按左下角的「中」", "Tap the round keys to start typing.\nThe bell rings near the end of each line.")
        hint.numberOfLines = 0
        hint.textAlignment = .center
        hint.font = UIFont(name: "Courier-Bold", size: 14)
        hint.textColor = TopBarView.cream.withAlphaComponent(0.55)
        hint.isUserInteractionEnabled = false
        view.addSubview(hint)
        view.addSubview(topBar)
        sink.frame = CGRect(x: 0, y: 200, width: 2, height: 30)
        sink.delegate = self
        sink.onEmptyDelete = { [weak self] in self?.enqueue(Self.backspaceToken) }
        view.addSubview(sink)

        guideProbe.isUserInteractionEnabled = false
        guideProbe.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(guideProbe)
        NSLayoutConstraint.activate([
            guideProbe.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            guideProbe.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guideProbe.widthAnchor.constraint(equalToConstant: 1),
            guideProbe.heightAnchor.constraint(equalToConstant: 1),
        ])

        keyboard.onPress = { [weak self] in self?.vintageKey($0) }
        ribbonLever.addTarget(self, action: #selector(toggleRibbon), for: .touchUpInside)
        ribbonLever.accessibilityLabel = L.t("色带颜色", "Ribbon color")
        keysButton.setImage(UIImage(systemName: "keyboard", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)), for: .normal)
        keysButton.accessibilityLabel = L.t("换回复古键盘", "Vintage keys")
        keysButton.addTarget(self, action: #selector(useVintageKeys), for: .touchUpInside)

        topBar.drawer.addTarget(self, action: #selector(openDrawer), for: .touchUpInside)
        topBar.newSheet.addTarget(self, action: #selector(newSheet), for: .touchUpInside)
        topBar.sound.addTarget(self, action: #selector(toggleSound), for: .touchUpInside)
        topBar.print.addTarget(self, action: #selector(openPrint), for: .touchUpInside)
        topBar.settings.addTarget(self, action: #selector(openSettings), for: .touchUpInside)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        paperClip.addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        paperClip.addGestureRecognizer(pinch)
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        double.numberOfTapsRequired = 2
        paperClip.addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(focus))
        single.require(toFail: double)
        paperClip.addGestureRecognizer(single)

        apply(settings, first: true)
        store.$settings.dropFirst().sink { [weak self] in self?.apply($0) }.store(in: &bag)
        store.$documentVersion.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.reloadDocument(feed: self?.store.feedOnReload ?? false) }
        }.store(in: &bag)
        store.$inkVersion.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.renderAll() }
        }.store(in: &bag)
        store.$focusTick.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.focus() }
        }.store(in: &bag)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didAppear else { return }
        didAppear = true
        focus()
        reloadDocument(feed: UserDefaults.standard.string(forKey: "prefill") == nil)
        startAutotype()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutMachine()
    }

    // MARK: Layout

    private func layoutMachine() {
        let w = view.bounds.width, h = view.bounds.height
        guard w > 0 else { return }
        let guideTop = guideProbe.frame.maxY
        let vintage = settings.keyboard == .vintage
        let keysH: CGFloat = vintage ? min(258, max(212, h * 0.272)) : 0
        keyboardTop = vintage ? guideTop - keysH : guideTop
        let bodyH: CGFloat = vintage ? (h >= 800 ? 86 : 60) : 30
        bodyTop = keyboardTop - bodyH
        paperBottom = bodyTop - ScaleView.height
        baselineY = paperBottom - 22
        strikeX = (w * 0.56).rounded()

        let key = "\(w)x\(h) \(guideTop) \(vintage) \(zoom) \(format.paper) \(format.pitch)"
        let changed = key != geometryKey
        geometryKey = key

        backdrop.frame = view.bounds
        topBar.frame = CGRect(x: 0, y: 0, width: w, height: view.safeAreaInsets.top + 46)
        paperClip.frame = CGRect(x: 0, y: 0, width: w, height: paperBottom)
        curveShade.frame = CGRect(x: 0, y: baselineY + 4, width: w, height: paperBottom - baselineY - 4)
        machineBody.compact = !vintage
        machineBody.basketDepth = bodyH - 8
        machineBody.strikeX = strikeX
        machineBody.frame = CGRect(x: 0, y: bodyTop, width: w, height: h - bodyTop)
        keyboard.isHidden = !vintage
        keyboard.keysHeight = keysH
        keyboard.frame = CGRect(x: 0, y: keyboardTop, width: w, height: h - keyboardTop)

        let lever: CGFloat = vintage ? 30 : 24
        let leverY = vintage ? bodyTop + bodyH - lever - 10 : bodyTop + (bodyH - lever) / 2 + 2
        ribbonLever.frame = CGRect(x: 66, y: leverY, width: lever + 14, height: lever)
        keysButton.isHidden = vintage
        keysButton.frame = CGRect(x: w - 66 - 44, y: leverY - 4, width: 44, height: lever + 8)
        keysButton.tintColor = settings.machine == .ivory ? settings.machine.palette.legend : TopBarView.cream

        applyZoomGeometry()
        let (l, r) = machineBody.spoolCenters
        ribbon.frame = view.bounds
        ribbon.strike = CGPoint(x: strikeX, y: baselineY)
        ribbon.left = CGPoint(x: l.x, y: bodyTop + l.y - machineBody.spoolRadius * 0.7)
        ribbon.right = CGPoint(x: r.x, y: bodyTop + r.y - machineBody.spoolRadius * 0.7)
        ribbon.layoutRest()
        positionComposition()
        updateHint()

        if changed && !paging { place(origin(store.layout.carriage)) }
    }

    /// Sizes that follow the zoom: the paper's scale, the platen's length, the scale's ticks.
    private func applyZoomGeometry() {
        let f = format
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paper.format = f
        paper.layer.transform = CATransform3DMakeScale(zoom, zoom, 1)
        platen.pageWidth = f.pageSize.width
        platen.zoom = zoom
        platen.layer.bounds = CGRect(x: 0, y: 0, width: platen.totalWidth, height: PlatenView.height)
        scale.format = f
        scale.zoom = zoom
        scale.layer.bounds = CGRect(x: 0, y: 0, width: f.pageSize.width * zoom, height: ScaleView.height)
        CATransaction.commit()
        let cell = f.cellWidth * zoom
        typeGuide.gap = cell + 4
        typeGuide.frame = CGRect(x: strikeX - cell / 2 - 14, y: baselineY + 3, width: cell + 28, height: bodyTop + 10 - baselineY - 3)
        ribbon.letter = f.fontSize * zoom
    }

    /// Where the paper's top-left corner must be for carriage position `c`.
    private func origin(_ c: Carriage) -> CGPoint {
        let f = format
        return CGPoint(x: strikeX - (f.x(col: c.col) + f.cellWidth / 2) * zoom,
                       y: baselineY - f.baseline(row: c.row) * zoom)
    }

    private func platenY() -> CGFloat { baselineY - 18 - PlatenView.rubberTop }

    private func place(_ o: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [paper.layer, platen.layer, scale.layer] { l.removeAnimation(forKey: "x"); l.removeAnimation(forKey: "y") }
        paper.layer.position = CGPoint(x: o.x + readOffset.x, y: o.y + readOffset.y)
        platen.layer.position = CGPoint(x: o.x + readOffset.x - platen.paperInset, y: platenY())
        scale.layer.position = CGPoint(x: o.x + readOffset.x, y: paperBottom)
        CATransaction.commit()
    }

    /// Moves the carriage sideways. With `slam`, it races in and bounces off the margin stop.
    private func slide(toX x: CGFloat, duration: Double, delay: Double = 0, slam: Bool = false,
                       timing: CAMediaTimingFunctionName = .easeOut) {
        let targets: [(CALayer, CGFloat)] = [(paper.layer, x), (platen.layer, x - platen.paperInset), (scale.layer, x)]
        let total = delay + duration
        for (l, tx) in targets {
            let from = (l.presentation() ?? l).position.x
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            l.position.x = tx
            CATransaction.commit()
            guard total > 0, abs(from - tx) > 0.1 else { l.removeAnimation(forKey: "x"); continue }
            let a = CAKeyframeAnimation(keyPath: "position.x")
            if slam {
                let kick = tx + min(4, abs(tx - from) * 0.02)
                a.values = [from, from, kick, tx]
                a.keyTimes = [0, NSNumber(value: delay / total), NSNumber(value: (delay + duration * 0.92) / total), 1]
                a.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .easeOut)]
            } else {
                a.values = [from, from, tx]
                a.keyTimes = [0, NSNumber(value: delay / total), 1]
                a.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: timing)]
            }
            a.duration = total
            l.add(a, forKey: "x")
        }
    }

    /// Rolls the paper up or down.
    private func roll(toY y: CGFloat, duration: Double, timing: CAMediaTimingFunctionName = .easeOut) {
        let l = paper.layer
        let from = (l.presentation() ?? l).position.y
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        l.position.y = y
        CATransaction.commit()
        guard duration > 0, abs(from - y) > 0.1 else { l.removeAnimation(forKey: "y"); return }
        let a = CABasicAnimation(keyPath: "position.y")
        a.fromValue = from
        a.toValue = y
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(name: timing)
        l.add(a, forKey: "y")
    }

    private func glide(to o: CGPoint, duration: Double) {
        slide(toX: o.x + readOffset.x, duration: duration, timing: .easeInEaseOut)
        roll(toY: o.y + readOffset.y, duration: duration, timing: .easeInEaseOut)
    }

    // MARK: Paper content

    private func reloadDocument(feed: Bool) {
        pageToken += 1
        paging = false
        pending.removeAll()
        overview = false
        readOffset = .zero
        zoom = CGFloat(settings.zoom)
        geometryKey = ""
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let c = store.layout.carriage
        showPage(c.page)
        let target = origin(c)
        if feed {
            place(target)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            paper.layer.position.y = paperBottom + 6
            CATransaction.commit()
            roll(toY: target.y, duration: 0.85, timing: .easeOut)
            TypewriterAudio.shared.play(.feed, volume: 0.9)
        } else {
            place(target)
        }
        resyncSink()
        refreshAutoShift()
        updateStatus()
        updateHint()
    }

    private func showPage(_ p: Int) {
        shownPage = p
        shownRows = Array(repeating: [], count: format.linesPerPage)
        paper.removeAllLines()
        updateRows()
    }

    private var pixelScale: CGFloat { min(5, max(1.5, zoom * UIScreen.main.scale)) }

    /// Re-inks the lines that changed since the paper was last drawn.
    private func updateRows() {
        let rows = store.layout.rows(page: shownPage)
        var changed: [Int] = []
        for r in rows.indices where r >= shownRows.count || rows[r] != shownRows[r] { changed.append(r) }
        shownRows = rows
        if changed.count <= 3 && renderedScale == pixelScale {
            for r in changed { renderRow(r, rows[r]) }
        } else {
            renderAll()
        }
    }

    private func renderRow(_ r: Int, _ strikes: [Strike]) {
        let result = strikes.isEmpty ? nil : store.renderer.lineImage(strikes, baseline: format.baseline(row: r), pixelsPerPoint: pixelScale)
        paper.setLine(r, image: result?.0, rect: result?.1 ?? .zero)
    }

    /// Every line at the current zoom, off the main thread.
    private func renderAll() {
        renderGeneration += 1
        let gen = renderGeneration
        let rows = shownRows
        let renderer = store.renderer
        let f = format
        let pps = pixelScale
        renderedScale = pps
        for (r, strikes) in rows.enumerated() where strikes.isEmpty { paper.setLine(r, image: nil, rect: .zero) }
        renderQueue.async { [weak self] in
            for (r, strikes) in rows.enumerated() where !strikes.isEmpty {
                let result = renderer.lineImage(strikes, baseline: f.baseline(row: r), pixelsPerPoint: pps)
                DispatchQueue.main.async {
                    guard let self, gen == self.renderGeneration, r < self.shownRows.count, self.shownRows[r] == strikes else { return }
                    self.paper.setLine(r, image: result?.0, rect: result?.1 ?? .zero)
                }
            }
        }
    }

    // MARK: Typing

    private func vintageKey(_ key: VintageKeyboardView.Key) {
        switch key {
        case .char:
            guard let s = keyboard.resolve(key) else { return }
            if keyboard.shift == .once { keyboard.shift = .off }
            autoShifted = false
            enqueue(s)
        case .space:
            enqueue(" ")
        case .ret:
            enqueue("\n")
        case .backspace:
            enqueue(Self.backspaceToken)
        case .shift:
            autoShifted = false
            TypewriterAudio.shared.play(.shift, volume: 0.75)
            Haptics.shared.light()
        case .globe:
            TypewriterAudio.shared.play(.lever)
            store.settings.keyboard = .system
        }
    }

    /// Keystrokes go through a queue so a whole Chinese phrase lands one character at a time.
    private func enqueue(_ s: String) {
        if s.count > 1 {
            pending.append(contentsOf: s.map(String.init))
        } else {
            pending.append(s)
        }
        drain()
    }

    private func drain() {
        guard drainTimer == nil, !pending.isEmpty else { return }
        let s = pending.removeFirst()
        perform(s)
        if !pending.isEmpty {
            // A pasted page types itself out quickly; a Chinese phrase lands one character at a time.
            let interval = pending.count > 40 ? 0.018 : 0.06
            drainTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                self?.drainTimer = nil
                self?.drain()
            }
        }
    }

    private func perform(_ s: String) {
        let before = store.layout.carriage
        let ev: TypeEvent
        switch s {
        case "\n", "\r": ev = store.returnCarriage()
        case Self.backspaceToken: ev = store.backspace()
        default: ev = store.type(s)
        }
        if overview || readOffset != .zero { returnToTyping() }
        feedback(ev, before: before, char: s)
        sync(ev, before: before)
        refreshAutoShift()
        updateStatus()
        updateHint()
    }

    private func feedback(_ ev: TypeEvent, before: Carriage, char: String) {
        let audio = TypewriterAudio.shared
        let now = store.layout.carriage
        if ev.contains(.strike) {
            audio.play(.key, volume: Float.random(in: 0.78...1))
            Haptics.shared.key()
            ribbon.lift(red: settings.redRibbon)
            swingTypebar(char)
            machineBody.advanceSpools()
        } else if ev.contains(.space) {
            audio.play(.space, volume: 0.85)
            Haptics.shared.light()
        }
        if ev.contains(.backspace) {
            audio.play(.backspace)
            Haptics.shared.light()
            if now.row != before.row || now.page != before.page { audio.play(.lever, volume: 0.8) }
        }
        if ev.contains(.lineFeed) {
            let cols = max(0, before.col - now.col)
            audio.playCarriage(columns: cols)
            let slam = 0.05 + Synth.travelTime(columns: cols)
            DispatchQueue.main.asyncAfter(deadline: .now() + slam) { Haptics.shared.carriage() }
        }
        if ev.contains(.bell) {
            audio.play(.bell, volume: 0.75, pan: 0.45)
        }
    }

    /// Moves the paper to wherever the carriage is now.
    private func sync(_ ev: TypeEvent, before: Carriage) {
        let now = store.layout.carriage
        if now.page != shownPage {
            guard !paging else { return }
            if now.page > shownPage {
                turnPage(from: before)
            } else {
                showPage(now.page)
                place(origin(now))
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.25
                paper.layer.add(fade, forKey: "fade")
            }
            return
        }
        updateRows()
        guard !paging else { return }
        let target = origin(now)
        if now.row > before.row {
            let cols = max(0, before.col - now.col)
            roll(toY: target.y + readOffset.y, duration: 0.13)
            slide(toX: target.x + readOffset.x, duration: Synth.travelTime(columns: cols), delay: 0.05, slam: cols > 0)
        } else if now.row < before.row {
            glide(to: target, duration: 0.22)
        } else if now.col != before.col {
            slide(toX: target.x + readOffset.x, duration: ev.contains(.backspace) ? 0.08 : 0.05)
        }
    }

    /// The finished sheet rolls up and out; a fresh one is wound in.
    private func turnPage(from before: Carriage) {
        paging = true
        pageToken += 1
        let token = pageToken
        let travel = Synth.travelTime(columns: before.col)
        slide(toX: origin(Carriage(page: 0, row: 0, col: 0)).x, duration: travel, delay: 0.05, slam: before.col > 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12 + travel) { [weak self] in
            guard let self, self.pageToken == token else { return }
            TypewriterAudio.shared.play(.eject, volume: 0.9)
            self.roll(toY: -self.format.pageSize.height * self.zoom - 80, duration: 0.55, timing: .easeIn)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.pageToken == token else { return }
                let c = self.store.layout.carriage
                self.showPage(c.page)
                let target = self.origin(c)
                self.place(CGPoint(x: target.x, y: self.paperBottom + 6))
                TypewriterAudio.shared.play(.feed, volume: 0.9)
                Haptics.shared.light()
                self.roll(toY: target.y, duration: 0.8, timing: .easeOut)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.82) { [weak self] in
                    guard let self, self.pageToken == token else { return }
                    self.paging = false
                    let now = self.store.layout.carriage
                    if now.page != self.shownPage {
                        self.turnPage(from: now)
                    } else {
                        self.updateRows()
                        self.glide(to: self.origin(now), duration: 0.15)
                    }
                }
            }
        }
    }

    private func swingTypebar(_ char: String) {
        guard settings.keyboard == .vintage else { return }
        let count = 38
        let i = Int(stableHash(char.lowercased()) % UInt64(count))
        let (p, rest) = machineBody.typebar(i, of: count)
        let pivot = CGPoint(x: p.x, y: p.y + bodyTop)
        let end = CGPoint(x: rest.x, y: rest.y + bodyTop)
        let hit = CGPoint(x: strikeX, y: baselineY - format.fontSize * zoom * 0.3)
        func line(_ e: CGPoint) -> CGPath {
            let path = UIBezierPath()
            path.move(to: pivot)
            path.addLine(to: e)
            return path.cgPath
        }
        let a = CAKeyframeAnimation(keyPath: "path")
        a.values = [line(end), line(hit), line(end)]
        a.keyTimes = [0, 0.4, 1]
        let o = CAKeyframeAnimation(keyPath: "opacity")
        o.values = [0.9, 1, 0]
        o.keyTimes = [0, 0.4, 1]
        let g = CAAnimationGroup()
        g.animations = [a, o]
        g.duration = 0.11
        typebar.path = line(end)
        typebar.add(g, forKey: "swing")
    }

    // MARK: Phone keyboard

    func textViewDidChange(_ tv: UITextView) {
        if let range = tv.markedTextRange, let m = tv.text(in: range), !m.isEmpty {
            if m.count != marked.count {
                TypewriterAudio.shared.play(.soft, volume: 0.9)
                Haptics.shared.light()
            }
            marked = m
            composition.text = m
            composition.isHidden = false
            positionComposition()
            return
        }
        if !marked.isEmpty {
            marked = ""
            composition.isHidden = true
        }
        let new = Array(tv.text ?? "")
        let old = Array(mirror)
        var p = 0
        while p < old.count && p < new.count && old[p] == new[p] { p += 1 }
        mirror = String(new)
        for _ in 0..<(old.count - p) { enqueue(Self.backspaceToken) }
        let inserted = String(new[p...])
        if !inserted.isEmpty { enqueue(inserted) }
        if new.count > 600 { resyncSink() }
    }

    /// Gives the phone keyboard the end of the text, so it can capitalize and predict sensibly.
    private func resyncSink() {
        guard sink.markedTextRange == nil else { return }
        let tail = store.tail(160)
        sink.text = tail
        mirror = tail
    }

    /// A first-sheet note on the dark above the paper, gone after the first keystroke.
    private func updateHint() {
        let show = store.isEmpty && settings.keyboard == .vintage && !overview
        hint.isHidden = !show
        guard show else { return }
        let paperTop = origin(store.layout.carriage).y
        let size = hint.sizeThatFits(CGSize(width: view.bounds.width - 40, height: 200))
        let y = max(topBar.frame.maxY + 12, paperTop - size.height - 28)
        hint.frame = CGRect(x: 20, y: y, width: view.bounds.width - 40, height: size.height)
    }

    private func positionComposition() {
        let size = composition.intrinsicContentSize
        composition.frame = CGRect(x: min(view.bounds.width - size.width - 8, max(8, strikeX - size.width / 2)),
                                   y: baselineY - format.lineHeight * zoom - size.height - 6,
                                   width: size.width, height: size.height)
    }

    @objc private func focus() {
        if !sink.isFirstResponder { sink.becomeFirstResponder() }
    }

    private func refreshAutoShift() {
        guard settings.keyboard == .vintage else { return }
        let want = settings.autoCapitalize && sentenceStart()
        if want && keyboard.shift == .off {
            keyboard.shift = .once
            autoShifted = true
        } else if !want && autoShifted && keyboard.shift == .once {
            keyboard.shift = .off
            autoShifted = false
        }
    }

    private func sentenceStart() -> Bool {
        var sawSpace = false
        for s in store.manuscript.strokes.reversed() {
            if s.isBackspace { return false }
            if s.isNewline { return true }
            if s.c == " " { sawSpace = true; continue }
            return sawSpace && ".!?".contains(s.c)
        }
        return true
    }

    // MARK: Settings

    private func apply(_ s: AppSettings, first: Bool = false) {
        let old = settings
        settings = s
        TypewriterAudio.shared.enabled = s.sound
        Haptics.shared.enabled = s.haptics
        topBar.setSound(s.sound && !TypewriterAudio.forcedOff)
        if first || s.machine != old.machine {
            machineBody.palette = s.machine.palette
            keyboard.palette = s.machine.palette
        }
        if first || s.paper != old.paper { paper.tone = s.paper }
        if first || s.redRibbon != old.redRibbon { drawRibbonLever() }
        if first || s.keyboard != old.keyboard {
            sink.inputView = s.keyboard == .vintage ? silentInput : nil
            sink.autocapitalizationType = s.keyboard == .vintage ? .none : .sentences
            if !first {
                resyncSink()
                sink.reloadInputViews()
                if s.keyboard == .vintage { refreshAutoShift() } else { keyboard.shift = .off }
                geometryKey = ""
                UIView.animate(withDuration: 0.25) { self.view.setNeedsLayout(); self.view.layoutIfNeeded() }
            }
        }
    }

    private func drawRibbonLever() {
        let red = settings.redRibbon
        let size = CGSize(width: 44, height: 30)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            let plate = UIBezierPath(roundedRect: CGRect(x: 1, y: 6, width: 42, height: 18), cornerRadius: 9)
            c.saveGState()
            c.addPath(plate.cgPath)
            c.clip()
            Chrome.fill(c, CGRect(x: 1, y: 6, width: 42, height: 18))
            c.restoreGState()
            UIColor(white: 0.08, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 7, y: 10, width: 10, height: 10)).fill()
            UIColor(red: 0.68, green: 0.14, blue: 0.12, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 27, y: 10, width: 10, height: 10)).fill()
            UIColor(white: 1, alpha: 0.95).setStroke()
            let ring = UIBezierPath(ovalIn: CGRect(x: red ? 24.5 : 4.5, y: 7.5, width: 15, height: 15))
            ring.lineWidth = 2
            ring.stroke()
        }
        ribbonLever.setImage(img, for: .normal)
        ribbonLever.accessibilityValue = red ? L.t("红色", "Red") : L.t("黑色", "Black")
    }

    @objc private func toggleRibbon() {
        store.settings.redRibbon.toggle()
        TypewriterAudio.shared.play(.lever)
        Haptics.shared.light()
    }

    @objc private func useVintageKeys() {
        TypewriterAudio.shared.play(.lever)
        store.settings.keyboard = .vintage
    }

    // MARK: Top bar

    private func updateStatus() {
        let c = store.layout.carriage
        topBar.status.text = L.t("第 \(c.page + 1) 页 · 第 \(c.row + 1) 行", "Page \(c.page + 1) · Line \(c.row + 1)")
    }

    @objc private func openDrawer() {
        sink.resignFirstResponder()
        onAction(.drawer)
    }

    @objc private func openSettings() {
        sink.resignFirstResponder()
        onAction(.settings)
    }

    @objc private func openPrint() {
        sink.resignFirstResponder()
        store.saveNow()
        onAction(.print)
    }

    @objc private func newSheet() {
        TypewriterAudio.shared.play(.eject, volume: 0.9)
        store.newManuscript()
    }

    @objc private func toggleSound() {
        store.settings.sound.toggle()
    }

    // MARK: Reading the page

    private func clampedOffset(_ p: CGPoint) -> CGPoint {
        let o = origin(store.layout.carriage)
        let pw = format.pageSize.width * zoom
        let w = view.bounds.width
        let minX = min(0, (w - 16 - pw) - o.x), maxX = max(0, 16 - o.x)
        let maxY = max(0, topBar.frame.maxY + 8 - o.y)
        let minY = -format.lineHeight * zoom * 4
        return CGPoint(x: min(maxX, max(minX, p.x)), y: min(maxY, max(minY, p.y)))
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        guard !paging else { return }
        switch g.state {
        case .began:
            panStart = readOffset
        case .changed:
            let t = g.translation(in: view)
            readOffset = clampedOffset(CGPoint(x: panStart.x + t.x, y: panStart.y + t.y))
            place(origin(store.layout.carriage))
        default:
            break
        }
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard !paging else { return }
        switch g.state {
        case .began:
            pinchStart = zoom
        case .changed:
            setZoom(min(2.6, max(0.6, pinchStart * g.scale)), rerender: false)
        case .ended, .cancelled:
            setZoom(zoom, rerender: true)
            overview = false
            store.settings.zoom = Double(zoom)
        default:
            break
        }
    }

    @objc private func doubleTapped() {
        guard !paging else { return }
        if overview {
            returnToTyping()
        } else {
            overview = true
            setZoom((view.bounds.width - 24) / format.pageSize.width, rerender: true)
            let o = origin(store.layout.carriage)
            readOffset = clampedOffset(CGPoint(x: 12 - o.x, y: max(0, topBar.frame.maxY + 6 - o.y)))
            place(o)
            crossfade()
        }
    }

    private func returnToTyping() {
        let typing = CGFloat(settings.zoom)
        overview = false
        readOffset = .zero
        if zoom != typing {
            setZoom(typing, rerender: true)
            place(origin(store.layout.carriage))
            crossfade()
        } else {
            glide(to: origin(store.layout.carriage), duration: 0.2)
        }
    }

    private func setZoom(_ z: CGFloat, rerender: Bool) {
        zoom = z
        applyZoomGeometry()
        readOffset = clampedOffset(readOffset)
        geometryKey = ""
        view.setNeedsLayout()
        view.layoutIfNeeded()
        place(origin(store.layout.carriage))
        if rerender && renderedScale != pixelScale { renderAll() }
    }

    private func crossfade() {
        for l in [paperClip.layer, platen.layer, scale.layer] {
            let t = CATransition()
            t.type = .fade
            t.duration = 0.22
            l.add(t, forKey: "fade")
        }
    }

    // MARK: Testing

    /// `-type "Hello|world"` types a script through the same path as the keys: `|` is return, `<` backspace, `~` a pause.
    /// `-prefill "..."` types a script instantly first, to start a test deep into a page.
    private func startAutotype() {
        if let prefill = UserDefaults.standard.string(forKey: "prefill"), !prefill.isEmpty {
            for ch in prefill {
                switch ch {
                case "|": _ = store.returnCarriage()
                case "<": _ = store.backspace()
                case "~": break
                default: _ = store.type(String(ch))
                }
            }
            reloadDocument(feed: false)
        }
        guard let script = UserDefaults.standard.string(forKey: "type"), !script.isEmpty else { return }
        let rate = UserDefaults.standard.double(forKey: "typeRate")
        var chars = Array(script)
        Timer.scheduledTimer(withTimeInterval: 1 / (rate > 0 ? rate : 9), repeats: true) { [weak self] timer in
            guard let self, !chars.isEmpty else { timer.invalidate(); return }
            let ch = chars.removeFirst()
            switch ch {
            case "|":
                self.keyboard.flash("\n")
                self.enqueue("\n")
            case "<":
                self.enqueue(Self.backspaceToken)
            case "~":
                break
            default:
                self.keyboard.flash(String(ch))
                self.enqueue(String(ch))
            }
        }
    }
}
