import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Renders the demo letters on the Mac: a page PNG, a close-up, and the PDF, so the ink can be judged without the app.
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tools/out")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func savePNG(_ image: CGImage, _ name: String) {
    let url = out.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

for (name, text, tone) in [("en", Demo.english, PaperTone.cream), ("zh", Demo.chinese, PaperTone.aged)] {
    var m = Demo.manuscript(text)
    m.strokes[0].red = false
    let layout = TypeLayout(format: m.format, strokes: m.strokes)
    let renderer = InkRenderer(format: m.format, machineSeed: m.machineSeed)
    let t0 = Date()
    let page = PDFExporter.pageImage(layout: layout, renderer: renderer, page: 0, pages: 1, tone: tone,
                                     pageNumbers: true, pixelsPerPoint: 2, seed: 7)!
    print(name, "page render", String(format: "%.0f ms", Date().timeIntervalSince(t0) * 1000), "cols", m.format.columns, "lines", m.format.linesPerPage)
    savePNG(page, "page-\(name).png")
    let close = PDFExporter.pageImage(layout: layout, renderer: renderer, page: 0, pages: 1, tone: tone,
                                      pageNumbers: false, pixelsPerPoint: 6, seed: 7)!
    savePNG(close.cropping(to: CGRect(x: 60 * 6, y: 70 * 6, width: 300 * 6, height: 110 * 6))!, "close-\(name).png")
    let pdf = out.appendingPathComponent("letter-\(name).pdf")
    let t1 = Date()
    try PDFExporter.export(m, title: "Demo", tone: tone, pageNumbers: true, to: pdf)
    let size = (try? FileManager.default.attributesOfItem(atPath: pdf.path)[.size] as? Int) ?? 0
    print(name, "pdf", String(format: "%.0f ms", Date().timeIntervalSince(t1) * 1000), size / 1024, "KB")
    print(layout.plainText.prefix(120))
}
