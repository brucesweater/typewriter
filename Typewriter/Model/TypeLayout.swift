import Foundation

/// One impression of a typeface on paper.
struct Strike: Equatable {
    var col: Int
    /// 1 for Latin type, 2 for a CJK character or anything else that needs a double cell.
    var width: Int
    var char: String
    var red: Bool
    /// Index of the keystroke that made it; seeds this impression's ink.
    var index: Int
}

struct Carriage: Equatable {
    var page = 0
    var row = 0
    var col = 0
}

/// What a keystroke did to the machine, so the view can play the right sounds and moves.
struct TypeEvent: OptionSet {
    let rawValue: Int
    static let strike = TypeEvent(rawValue: 1 << 0)
    static let space = TypeEvent(rawValue: 1 << 1)
    static let lineFeed = TypeEvent(rawValue: 1 << 2)
    /// The return happened by itself at the right margin.
    static let wrapped = TypeEvent(rawValue: 1 << 3)
    static let newPage = TypeEvent(rawValue: 1 << 4)
    static let bell = TypeEvent(rawValue: 1 << 5)
    static let backspace = TypeEvent(rawValue: 1 << 6)
    /// A word carried down to the new line by the automatic return.
    static let carried = TypeEvent(rawValue: 1 << 7)
    static let pageBack = TypeEvent(rawValue: 1 << 8)
}

/// Plays a manuscript's keystrokes onto sheets of paper, the way the carriage would.
final class TypeLayout {
    let format: PageFormat
    private(set) var pages: [[[Strike]]]
    private(set) var carriage = Carriage()
    /// Column where the word under the carriage began, if it can still be carried to the next line.
    private var wordStart: Int?

    init(format: PageFormat) {
        self.format = format
        pages = [Array(repeating: [], count: format.linesPerPage)]
    }

    convenience init(format: PageFormat, strokes: [Stroke]) {
        self.init(format: format)
        for (i, s) in strokes.enumerated() { apply(s, index: i) }
    }

    var pageCount: Int { pages.count }

    func rows(page: Int) -> [[Strike]] {
        page < pages.count ? pages[page] : Array(repeating: [], count: format.linesPerPage)
    }

    /// Pages that carry ink, plus the one in the machine.
    var usedPageCount: Int {
        var n = pages.count
        while n > 1 && n - 1 > carriage.page && pages[n - 1].allSatisfy(\.isEmpty) { n -= 1 }
        return n
    }

    @discardableResult
    func apply(_ stroke: Stroke, index: Int) -> TypeEvent {
        var ev: TypeEvent = []
        let cols = format.columns

        if stroke.isNewline {
            lineFeed(&ev)
            return ev
        }
        if stroke.isBackspace {
            if carriage.col > 0 { carriage.col -= 1 }
            wordStart = nil
            ev.insert(.backspace)
            return ev
        }

        let c = stroke.c
        if c == "\t" {
            let next = (carriage.col / 5 + 1) * 5
            if next >= cols {
                lineFeed(&ev)
                ev.insert(.wrapped)
            } else {
                ringBell(from: carriage.col, to: next, &ev)
                carriage.col = next
            }
            wordStart = nil
            ev.insert(.space)
            return ev
        }
        if c.allSatisfy(\.isWhitespace) {
            if carriage.col >= cols {
                lineFeed(&ev)
                ev.insert(.wrapped)
            } else {
                ringBell(from: carriage.col, to: carriage.col + 1, &ev)
                carriage.col += 1
            }
            wordStart = nil
            ev.insert(.space)
            return ev
        }

        let previous = pages[carriage.page][carriage.row].last
        let w = Self.width(of: c, after: previous)
        if carriage.col + w > cols {
            if Self.isHangable(c) && carriage.col + w <= cols + 2 {
                // Punctuation may hang into the margin rather than start a line.
            } else {
                var carried: [Strike] = []
                var carriedWidth = 0
                if w == 1, let ws = wordStart, ws > 0, carriage.col - ws <= cols / 2 {
                    let p = carriage.page, r = carriage.row
                    carried = pages[p][r].filter { $0.col >= ws }.map { var s = $0; s.col -= ws; return s }
                    pages[p][r].removeAll { $0.col >= ws }
                    carriedWidth = carriage.col - ws
                }
                lineFeed(&ev)
                ev.insert(.wrapped)
                if !carried.isEmpty {
                    pages[carriage.page][carriage.row].append(contentsOf: carried)
                    carriage.col = carriedWidth
                    wordStart = 0
                    ev.insert(.carried)
                }
            }
        }

        let start = carriage.col
        pages[carriage.page][carriage.row].append(Strike(col: start, width: w, char: c, red: stroke.red, index: index))
        carriage.col += w
        if w == 2 {
            wordStart = nil
        } else if wordStart == nil {
            wordStart = start
        }
        ev.insert(.strike)
        if !ev.contains(.wrapped) { ringBell(from: start, to: carriage.col, &ev) }
        return ev
    }

    private func ringBell(from: Int, to: Int, _ ev: inout TypeEvent) {
        if from < format.bellColumn && to >= format.bellColumn { ev.insert(.bell) }
    }

    private func lineFeed(_ ev: inout TypeEvent) {
        ev.insert(.lineFeed)
        wordStart = nil
        carriage.col = 0
        carriage.row += 1
        if carriage.row >= format.linesPerPage {
            carriage.row = 0
            carriage.page += 1
            if carriage.page >= pages.count {
                pages.append(Array(repeating: [], count: format.linesPerPage))
            }
            ev.insert(.newPage)
        }
    }

    // MARK: Text

    /// A typed line as plain text; where characters were struck over each other, the last one wins.
    func text(page: Int, row: Int) -> String {
        let strikes = rows(page: page)[row]
        guard let end = strikes.map({ $0.col + $0.width }).max() else { return "" }
        var cells = [String?](repeating: nil, count: end)
        for s in strikes.sorted(by: { $0.index < $1.index }) {
            cells[s.col] = s.char
            if s.width == 2 && s.col + 1 < end { cells[s.col + 1] = "" }
        }
        var line = cells.map { $0 ?? " " }.joined()
        while line.hasSuffix(" ") { line.removeLast() }
        return line
    }

    var plainText: String {
        var out: [String] = []
        for p in 0..<usedPageCount {
            var lines = (0..<format.linesPerPage).map { text(page: p, row: $0) }
            while let last = lines.last, last.isEmpty { lines.removeLast() }
            out.append(lines.joined(separator: "\n"))
        }
        return out.joined(separator: "\n\n")
    }

    // MARK: Character classes

    /// Characters that take two cells: CJK, fullwidth forms, emoji. Curly quotes, dashes and the
    /// ellipsis follow the character before them, so they sit right inside Chinese text.
    static func width(of c: String, after previous: Strike?) -> Int {
        if isWide(c) { return 2 }
        if let s = c.unicodeScalars.first, c.unicodeScalars.count == 1,
           [0x2018, 0x2019, 0x201C, 0x201D, 0x2026, 0x2014, 0x00B7].contains(s.value),
           previous?.width == 2 {
            return 2
        }
        return 1
    }

    static func isWide(_ c: String) -> Bool {
        guard let s = c.unicodeScalars.first else { return false }
        let v = s.value
        switch v {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
             0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFF60,
             0xFFE0...0xFFE6, 0x1F300...0x1F64F, 0x1F900...0x1F9FF, 0x1FA70...0x1FAFF, 0x20000...0x3FFFD:
            return true
        default:
            return s.properties.isEmojiPresentation || c.unicodeScalars.count > 1 && s.properties.isEmoji
        }
    }

    /// Punctuation that may stand past the right margin instead of opening a new line.
    static func isHangable(_ c: String) -> Bool {
        ".,;:!?'\")]}”’，。、；：！？）」』》〉".contains(c)
    }
}
