import Foundation
import SwiftUI

/// The documents and settings. Typing goes straight into `manuscript` and `layout`; SwiftUI only
/// hears about changes that matter to it (settings, the drawer, a different document).
@MainActor
final class Store: ObservableObject {
    @Published var settings: AppSettings {
        didSet { if settings != oldValue { settings.save() } }
    }
    @Published private(set) var library: [ManuscriptInfo] = []
    /// Bumped whenever the machine must show a different or reflowed document.
    @Published private(set) var documentVersion = 0
    /// Bumped when the same page must be re-inked (a typeface arrived).
    @Published private(set) var inkVersion = 0
    /// Bumped when a panel closes and the typewriter should take the keyboard back.
    @Published private(set) var focusTick = 0

    private(set) var manuscript: Manuscript
    private(set) var layout: TypeLayout
    private(set) var renderer: InkRenderer
    /// Whether the last document change should be shown as a new sheet rolling in.
    private(set) var feedOnReload = true

    private var saveTask: Task<Void, Never>?
    private var thumbnails: [UUID: (Date, CGImage)] = [:]
    private let folder: URL

    init() {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Manuscripts", isDirectory: true)
        let args = UserDefaults.standard
        if args.bool(forKey: "reset") {
            try? FileManager.default.removeItem(at: folder)
            AppSettings.reset()
            UserDefaults.standard.removeObject(forKey: "current")
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        settings = AppSettings.load()

        var m = Manuscript()
        if args.bool(forKey: "demo") {
            m = Demo.manuscript(L.zh ? Demo.chinese : Demo.english)
            m.id = UUID()
        } else if let s = UserDefaults.standard.string(forKey: "current"), let id = UUID(uuidString: s),
                  let saved = Self.read(folder.appendingPathComponent(id.uuidString + ".json")) {
            m = saved
        }
        manuscript = m
        layout = TypeLayout(format: m.format, strokes: m.strokes)
        renderer = InkRenderer(format: m.format, machineSeed: m.machineSeed)
        UserDefaults.standard.set(m.id.uuidString, forKey: "current")
        if args.bool(forKey: "demo") { write(m) }
        refreshLibrary()

        TypeFonts.requestSongti { [weak self] ok in
            guard ok, let self, self.renderer.format == self.manuscript.format else { return }
            self.renderer = InkRenderer(format: self.manuscript.format, machineSeed: self.manuscript.machineSeed)
            if self.manuscript.strokes.contains(where: { TypeLayout.isWide($0.c) }) { self.inkVersion += 1 }
        }
    }

    // MARK: Typing

    func type(_ c: String) -> TypeEvent {
        let stroke = Stroke(c: c, red: settings.redRibbon)
        manuscript.strokes.append(stroke)
        let ev = layout.apply(stroke, index: manuscript.strokes.count - 1)
        changed()
        return ev
    }

    func returnCarriage() -> TypeEvent {
        type(Stroke.newline)
    }

    /// Correction tape lifts the last character; the strict machine only steps back.
    func backspace() -> TypeEvent {
        if settings.backspace == .overstrike {
            return type(Stroke.backspace)
        }
        guard !manuscript.strokes.isEmpty else { return [.backspace] }
        let before = layout.carriage
        manuscript.strokes.removeLast()
        layout = TypeLayout(format: manuscript.format, strokes: manuscript.strokes)
        changed()
        var ev: TypeEvent = [.backspace]
        if layout.carriage.page < before.page { ev.insert(.pageBack) }
        return ev
    }

    var isEmpty: Bool { manuscript.strokes.isEmpty }
    var lastStroke: Stroke? { manuscript.strokes.last }

    /// The typed text as the phone keyboard should see it: no backspaces, just the tail.
    func tail(_ n: Int) -> String {
        var out: [String] = []
        for s in manuscript.strokes.reversed() {
            if s.isBackspace { continue }
            out.append(s.c)
            if out.count >= n { break }
        }
        return out.reversed().joined()
    }

    private func changed() {
        manuscript.modified = Date()
        scheduleSave()
    }

    // MARK: Documents

    /// A blank sheet. If the one in the machine is still blank, it is simply wound in again;
    /// a new manuscript is only written to the drawer once something is typed on it.
    func newManuscript() {
        saveNow()
        var m = Manuscript()
        m.format = manuscript.format
        if manuscript.strokes.isEmpty { m.id = manuscript.id }
        show(m, feed: true)
        refreshLibrary()
    }

    func open(_ id: UUID) {
        guard id != manuscript.id else { focus(); return }
        saveNow()
        guard let m = Self.read(url(id)) else { return }
        show(m, feed: true)
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        if id == manuscript.id {
            if let next = library.first(where: { $0.id != id }), let m = Self.read(url(next.id)) {
                show(m, feed: true)
            } else {
                show(Manuscript(), feed: true)
            }
        }
        refreshLibrary()
    }

    /// Paper size, pitch and line spacing reflow the whole document.
    func setFormat(_ f: PageFormat) {
        guard f != manuscript.format else { return }
        manuscript.format = f
        show(manuscript, feed: false)
        scheduleSave()
    }

    func focus() { focusTick += 1 }

    private func show(_ m: Manuscript, feed: Bool) {
        manuscript = m
        layout = TypeLayout(format: m.format, strokes: m.strokes)
        renderer = InkRenderer(format: m.format, machineSeed: m.machineSeed)
        UserDefaults.standard.set(m.id.uuidString, forKey: "current")
        feedOnReload = feed
        documentVersion += 1
    }

    /// The first sheet of a manuscript, small, for the drawer.
    func thumbnail(_ info: ManuscriptInfo) async -> CGImage? {
        if let (date, image) = thumbnails[info.id], date == info.modified { return image }
        let m = info.id == manuscript.id ? manuscript : Self.read(url(info.id))
        guard let m else { return nil }
        let tone = settings.paper
        let image = await Task.detached(priority: .utility) { () -> CGImage? in
            let layout = TypeLayout(format: m.format, strokes: m.strokes)
            let renderer = InkRenderer(format: m.format, machineSeed: m.machineSeed)
            return PDFExporter.pageImage(layout: layout, renderer: renderer, page: 0, pages: 1, tone: tone,
                                         pageNumbers: false, pixelsPerPoint: 0.4, seed: 1)
        }.value
        if let image { thumbnails[info.id] = (info.modified, image) }
        return image
    }

    // MARK: Saving

    private func url(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard !manuscript.strokes.isEmpty || FileManager.default.fileExists(atPath: url(manuscript.id).path) else { return }
        write(manuscript)
        updateInfo(for: manuscript)
    }

    private func write(_ m: Manuscript) {
        guard let data = try? JSONEncoder().encode(m) else { return }
        let target = url(m.id)
        DispatchQueue.global(qos: .utility).async { try? data.write(to: target, options: .atomic) }
    }

    private static func read(_ url: URL) -> Manuscript? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Manuscript.self, from: data)
    }

    private func info(_ m: Manuscript) -> ManuscriptInfo {
        let l = m.id == manuscript.id ? layout : TypeLayout(format: m.format, strokes: m.strokes)
        return ManuscriptInfo(id: m.id, title: m.title, modified: m.modified, pages: PDFExporter.pageCount(l), words: m.wordCount)
    }

    private func updateInfo(for m: Manuscript) {
        let i = info(m)
        if let k = library.firstIndex(where: { $0.id == m.id }) {
            library[k] = i
        } else {
            library.insert(i, at: 0)
        }
        library.sort { $0.modified > $1.modified }
    }

    func refreshLibrary() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var items: [ManuscriptInfo] = files.filter { $0.pathExtension == "json" }.compactMap { u in
            guard let id = UUID(uuidString: u.deletingPathExtension().lastPathComponent) else { return nil }
            if id == manuscript.id { return info(manuscript) }
            return Self.read(u).map(info)
        }
        if !items.contains(where: { $0.id == manuscript.id }) { items.append(info(manuscript)) }
        library = items.sorted { $0.modified > $1.modified }
    }
}
