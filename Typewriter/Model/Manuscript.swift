import Foundation

/// One keystroke that reached the paper: a character, a carriage return, or (in strict mode) a backspace.
struct Stroke: Equatable {
    var c: String
    var red = false

    static let newline = "\n"
    static let backspace = "\u{8}"

    var isNewline: Bool { c == Self.newline }
    var isBackspace: Bool { c == Self.backspace }
}

/// A typed document: the exact sequence of keystrokes, replayed onto paper by `TypeLayout`.
struct Manuscript: Identifiable, Codable {
    var id = UUID()
    var created = Date()
    var modified = Date()
    var format = PageFormat()
    /// Gives every document its own machine: the small misalignments of each typebar.
    var machineSeed = UInt32.random(in: 1...UInt32.max)
    var strokes: [Stroke] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case id, created, modified, format, machineSeed, chars, red
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        created = try c.decode(Date.self, forKey: .created)
        modified = try c.decode(Date.self, forKey: .modified)
        format = try c.decodeIfPresent(PageFormat.self, forKey: .format) ?? PageFormat()
        machineSeed = try c.decode(UInt32.self, forKey: .machineSeed)
        let chars = try c.decode([String].self, forKey: .chars)
        let red = Set(try c.decodeIfPresent([Int].self, forKey: .red) ?? [])
        strokes = chars.enumerated().map { Stroke(c: $0.element, red: red.contains($0.offset)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(created, forKey: .created)
        try c.encode(modified, forKey: .modified)
        try c.encode(format, forKey: .format)
        try c.encode(machineSeed, forKey: .machineSeed)
        try c.encode(strokes.map(\.c), forKey: .chars)
        try c.encode(strokes.indices.filter { strokes[$0].red }, forKey: .red)
    }

    /// The first typed line, used as the document's name.
    var title: String {
        var line = ""
        for s in strokes {
            if s.isNewline {
                if !line.trimmingCharacters(in: .whitespaces).isEmpty { break }
                line = ""
            } else if s.isBackspace {
                continue
            } else {
                line += s.c
                if line.count > 48 { break }
            }
        }
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.count > 40 ? String(t.prefix(40)) + "…" : t
    }

    /// Characters on paper, not counting spaces and returns.
    var characterCount: Int {
        strokes.reduce(0) { $0 + ($1.isNewline || $1.isBackspace || $1.c.allSatisfy(\.isWhitespace) ? 0 : 1) }
    }

    /// Words, counting each CJK character as one.
    var wordCount: Int {
        var words = 0
        var inWord = false
        for s in strokes {
            if s.isBackspace { continue }
            if s.isNewline || s.c.allSatisfy(\.isWhitespace) {
                inWord = false
            } else if TypeLayout.isWide(s.c) {
                words += 1
                inWord = false
            } else if !inWord {
                words += 1
                inWord = true
            }
        }
        return words
    }
}

/// What the manuscript drawer lists, without holding every document in memory.
struct ManuscriptInfo: Identifiable, Equatable {
    var id: UUID
    var title: String
    var modified: Date
    var pages: Int
    var words: Int
}
