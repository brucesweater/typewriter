import CoreGraphics

/// Physical sheet sizes, in PostScript points (1/72 inch).
enum PaperSize: String, Codable, CaseIterable, Identifiable {
    case a4, letter
    var id: String { rawValue }
    var size: CGSize {
        switch self {
        case .a4: return CGSize(width: 595.28, height: 841.89)
        case .letter: return CGSize(width: 612, height: 792)
        }
    }
}

/// Typewriter type sizes: pica types 10 characters per inch, elite 12.
enum Pitch: String, Codable, CaseIterable, Identifiable {
    case pica, elite
    var id: String { rawValue }
    var cellWidth: CGFloat { self == .pica ? 7.2 : 6.0 }
    var fontSize: CGFloat { self == .pica ? 12 : 10 }
}

/// The line-space lever: 6 lines per inch, times this factor.
enum LineSpacing: String, Codable, CaseIterable, Identifiable {
    case single, oneHalf, double
    var id: String { rawValue }
    var factor: CGFloat {
        switch self {
        case .single: return 1
        case .oneHalf: return 1.5
        case .double: return 2
        }
    }
}

/// Where every character lands on a sheet. All values are in paper points, y down from the top edge.
struct PageFormat: Codable, Equatable {
    var paper: PaperSize = .a4
    var pitch: Pitch = .pica
    var spacing: LineSpacing = .oneHalf

    static let margin: CGFloat = 72

    var pageSize: CGSize { paper.size }
    var cellWidth: CGFloat { pitch.cellWidth }
    var fontSize: CGFloat { pitch.fontSize }
    var lineHeight: CGFloat { 12 * spacing.factor }

    var columns: Int {
        Int(((pageSize.width - 2 * Self.margin) / cellWidth).rounded(.down))
    }

    var linesPerPage: Int {
        let usable = pageSize.height - 2 * Self.margin - fontSize * 0.8
        return Int((usable / lineHeight).rounded(.down)) + 1
    }

    /// The margin bell rings when the carriage reaches this column, a few characters before the stop.
    var bellColumn: Int { columns - 7 }

    func x(col: Int) -> CGFloat { Self.margin + CGFloat(col) * cellWidth }
    func baseline(row: Int) -> CGFloat { Self.margin + fontSize * 0.8 + CGFloat(row) * lineHeight }
}
