import PDFKit
import SwiftUI

/// Prints the manuscript to a typewritten PDF, shows it, and hands it to the share sheet.
struct PrintView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var url: URL?
    @State private var progress = 0.0
    @State private var printing = true
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.10, green: 0.085, blue: 0.075).ignoresSafeArea()
                if let url {
                    PDFPreview(url: url)
                        .id(url)
                        .ignoresSafeArea(edges: .bottom)
                        .opacity(printing ? 0.35 : 1)
                }
                if printing {
                    VStack(spacing: 14) {
                        ProgressView(value: progress)
                            .frame(width: 180)
                            .tint(Color(red: 0.95, green: 0.9, blue: 0.8))
                        Text(L.t("正在打印…", "Printing…"))
                            .font(.custom("Courier-Bold", size: 16))
                            .foregroundStyle(Color(red: 0.95, green: 0.9, blue: 0.8))
                    }
                }
            }
            .navigationTitle(fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("关闭", "Close")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let url, !printing {
                        ShareLink(item: url) {
                            Label(L.t("导出 PDF", "Export PDF"), systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { options }
            .task(id: "\(store.settings.paper.rawValue)-\(store.settings.pageNumbers)") {
                await render()
            }
        }
    }

    /// Paper, page numbers and copy, on a strip along the bottom.
    private var options: some View {
        HStack(spacing: 14) {
            Picker(L.t("纸张", "Paper"), selection: $store.settings.paper) {
                ForEach(PaperTone.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            Button {
                store.settings.pageNumbers.toggle()
            } label: {
                Image(systemName: store.settings.pageNumbers ? "number.square.fill" : "number.square")
                    .font(.title3)
            }
            .accessibilityLabel(L.t("页码", "Page numbers"))
            Button {
                UIPasteboard.general.string = store.layout.plainText
                copied = true
            } label: {
                Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.title3)
            }
            .accessibilityLabel(L.t("复制文字", "Copy text"))
        }
        .tint(Color(red: 0.95, green: 0.9, blue: 0.8))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private var fileName: String {
        var t = store.manuscript.title
        t = t.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n")).joined(separator: " ")
        t = t.trimmingCharacters(in: .whitespaces)
        while let last = t.last, "….,;:!?。，；：！？ ".contains(last) { t.removeLast() }
        if t.isEmpty {
            t = L.t("打字稿 ", "Typescript ") + store.manuscript.modified.formatted(date: .numeric, time: .omitted)
                .replacingOccurrences(of: "/", with: "-")
        }
        return String(t.prefix(40))
    }

    private func render() async {
        printing = true
        progress = 0
        let m = store.manuscript
        let tone = store.settings.paper
        let numbers = store.settings.pageNumbers
        let name = fileName
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Typescripts", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(name + ".pdf")
        let ok = await Task.detached(priority: .userInitiated) {
            do {
                try PDFExporter.export(m, title: name, tone: tone, pageNumbers: numbers, to: file) { p in
                    Task { @MainActor in progress = p }
                }
                return true
            } catch {
                return false
            }
        }.value
        if ok { url = file }
        printing = false
    }
}

struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displaysPageBreaks = true
        v.pageShadowsEnabled = true
        v.backgroundColor = UIColor(red: 0.10, green: 0.085, blue: 0.075, alpha: 1)
        v.document = PDFDocument(url: url)
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {}
}
