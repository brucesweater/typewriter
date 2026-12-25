import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns a manuscript into a PDF that looks typed: every page is the inked sheet as a picture,
/// with the words laid invisibly on top so they can still be searched and copied.
enum PDFExporter {
    struct Failure: Error {}

    static func pageCount(_ layout: TypeLayout) -> Int {
        var n = layout.pageCount
        while n > 1 && layout.rows(page: n - 1).allSatisfy(\.isEmpty) { n -= 1 }
        return n
    }

    static func export(_ m: Manuscript, title: String, tone: PaperTone, pageNumbers: Bool, dpi: CGFloat = 220,
                       to url: URL, progress: ((Double) -> Void)? = nil) throws {
        let layout = TypeLayout(format: m.format, strokes: m.strokes)
        let renderer = InkRenderer(format: m.format, machineSeed: m.machineSeed)
        var box = CGRect(origin: .zero, size: m.format.pageSize)
        let info: [CFString: Any] = [kCGPDFContextTitle: title, kCGPDFContextCreator: "Typewriter"]
        try? FileManager.default.removeItem(at: url)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, info as CFDictionary) else { throw Failure() }
        let count = pageCount(layout)
        for p in 0..<count {
            autoreleasepool {
                let seed = UInt64(m.machineSeed) &* 31 &+ UInt64(p)
                guard let sheet = pageImage(layout: layout, renderer: renderer, page: p, pages: count, tone: tone,
                                            pageNumbers: pageNumbers, pixelsPerPoint: dpi / 72, seed: seed) else { return }
                pdf.beginPDFPage(nil)
                pdf.draw(jpeg(sheet) ?? sheet, in: box)
                drawTextLayer(layout: layout, page: p, in: pdf)
                pdf.endPDFPage()
            }
            progress?(Double(p + 1) / Double(count))
        }
        pdf.closePDF()
    }

    /// One typed sheet, paper and ink.
    static func pageImage(layout: TypeLayout, renderer: InkRenderer, page: Int, pages: Int, tone: PaperTone,
                          pageNumbers: Bool, pixelsPerPoint: CGFloat, seed: UInt64) -> CGImage? {
        let format = layout.format
        guard let ctx = PaperTexture.sheetContext(tone, pageSize: format.pageSize, pixelsPerPoint: pixelsPerPoint, seed: seed)
        else { return nil }
        for (row, strikes) in layout.rows(page: page).enumerated() where !strikes.isEmpty {
            renderer.draw(strikes, baseline: format.baseline(row: row), in: ctx, deviceScale: pixelsPerPoint)
        }
        if pageNumbers && pages > 1 && page > 0 {
            renderer.draw(pageNumber(page + 1, format: format), baseline: format.pageSize.height - 40,
                          in: ctx, deviceScale: pixelsPerPoint)
        }
        return ctx.makeImage()
    }

    /// "- 2 -", centred under the text, typed like everything else.
    static func pageNumber(_ n: Int, format: PageFormat) -> [Strike] {
        let text = Array("- \(n) -")
        let start = (format.columns - text.count) / 2
        return text.enumerated().compactMap { i, ch in
            ch == " " ? nil : Strike(col: start + i, width: 1, char: String(ch), red: false, index: -1000 * n - i)
        }
    }

    private static func jpeg(_ image: CGImage) -> CGImage? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(dest), let src = CGImageSourceCreateWithData(data, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// Invisible text at the exact cells of the typed characters.
    private static func drawTextLayer(layout: TypeLayout, page: Int, in pdf: CGContext) {
        let format = layout.format
        let latin = CTFontCreateWithName("Courier" as CFString, format.fontSize, nil)
        let cjk = CTFontCreateWithName(TypeFonts.cjkName as CFString, format.fontSize * 1.08, nil)
        let height = format.pageSize.height
        pdf.saveGState()
        pdf.setTextDrawingMode(.invisible)
        pdf.textMatrix = .identity
        for row in 0..<format.linesPerPage {
            let text = layout.text(page: page, row: row)
            guard !text.isEmpty else { continue }
            let strikes = layout.rows(page: page)[row]
            let wideCols = Set(strikes.filter { $0.width == 2 }.map(\.col))
            let s = NSMutableAttributedString()
            var col = 0
            for ch in text {
                let str = String(ch)
                if str.isEmpty { continue }
                let wide = wideCols.contains(col)
                let font = wide ? cjk : latin
                let cell = format.cellWidth * CGFloat(wide ? 2 : 1)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: str, attributes: [.init(kCTFontAttributeName as String): font]))
                let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                s.append(NSAttributedString(string: str, attributes: [
                    .init(kCTFontAttributeName as String): font,
                    .init(kCTKernAttributeName as String): cell - advance,
                ]))
                col += wide ? 2 : 1
            }
            pdf.textPosition = CGPoint(x: format.x(col: 0), y: height - format.baseline(row: row))
            CTLineDraw(CTLineCreateWithAttributedString(s), pdf)
        }
        pdf.restoreGState()
    }
}
