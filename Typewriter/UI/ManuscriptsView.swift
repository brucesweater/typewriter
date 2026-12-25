import SwiftUI

/// The drawer of typed sheets.
struct ManuscriptsView: View {
    @EnvironmentObject private var store: Store
    let close: () -> Void
    @State private var pendingDelete: ManuscriptInfo?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.newManuscript()
                        close()
                    } label: {
                        Label(L.t("放一张新纸", "Feed a new sheet"), systemImage: "doc.badge.plus")
                    }
                }
                Section(L.t("抽屉里的稿件", "In the drawer")) {
                    ForEach(store.library) { item in
                        Button {
                            store.open(item.id)
                            close()
                        } label: {
                            row(item)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) { pendingDelete = item } label: {
                                Label(L.t("删除", "Delete"), systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle(L.t("稿件", "Manuscripts"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("完成", "Done"), action: close)
                }
            }
            .confirmationDialog(L.t("把这份稿件扔掉？", "Throw this manuscript away?"),
                                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                                titleVisibility: .visible) {
                Button(L.t("删除", "Delete"), role: .destructive) {
                    if let item = pendingDelete { store.delete(item.id) }
                    pendingDelete = nil
                }
            } message: {
                Text(L.t("删除后无法找回。", "This can't be undone."))
            }
        }
        .onAppear {
            store.saveNow()
            store.refreshLibrary()
        }
    }

    private func row(_ item: ManuscriptInfo) -> some View {
        HStack(spacing: 14) {
            Thumbnail(item: item)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title.isEmpty ? L.t("无题", "Untitled") : item.title)
                    .font(.custom("Courier-Bold", size: 16))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(details(item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if item.id == store.manuscript.id {
                Text(L.t("在机器上", "In the machine"))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.accentColor.opacity(0.2)))
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func details(_ item: ManuscriptInfo) -> String {
        let date = item.modified.formatted(date: .abbreviated, time: .shortened)
        let pages = L.t("\(item.pages) 页", item.pages == 1 ? "1 page" : "\(item.pages) pages")
        let words = L.t("\(item.words) 字", item.words == 1 ? "1 word" : "\(item.words) words")
        return "\(date) · \(pages) · \(words)"
    }
}

/// A little picture of the first sheet.
private struct Thumbnail: View {
    @EnvironmentObject private var store: Store
    let item: ManuscriptInfo
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Color(cgColor: store.settings.paper.color))
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
        }
        .frame(width: 42, height: 58)
        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        .task(id: item.modified) { image = await store.thumbnail(item) }
    }
}
