import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(L.t("声音与手感", "Sound & Feel")) {
                    Toggle(L.t("打字声音", "Typing sounds"), isOn: $store.settings.sound)
                    Toggle(L.t("震动反馈", "Haptics"), isOn: $store.settings.haptics)
                }

                Section {
                    Picker(L.t("键盘", "Keyboard"), selection: $store.settings.keyboard) {
                        Text(L.t("复古圆键", "Vintage keys")).tag(KeyboardMode.vintage)
                        Text(L.t("系统键盘", "System keyboard")).tag(KeyboardMode.system)
                    }
                    Toggle(L.t("句首自动大写", "Capitalize sentences"), isOn: $store.settings.autoCapitalize)
                    Picker(L.t("退格键", "Backspace"), selection: $store.settings.backspace) {
                        Text(L.t("修正带", "Correction tape")).tag(BackspaceMode.erase)
                        Text(L.t("老式叠打", "Strike over")).tag(BackspaceMode.overstrike)
                    }
                } header: {
                    Text(L.t("打字", "Typing"))
                } footer: {
                    Text(L.t("想打中文，用系统键盘。修正带会擦掉上一个字；老式叠打只让滑架退一格，下一个字会叠在上面，和真的打字机一样。",
                             "Use the system keyboard for Chinese and other languages. Correction tape lifts the last letter off the page; strike over only steps the carriage back, so the next letter lands on top, like the real thing."))
                }

                Section(L.t("机器与纸", "Machine & Paper")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L.t("机身颜色", "Body color"))
                        HStack(spacing: 14) {
                            ForEach(MachineColor.allCases) { c in
                                Button {
                                    store.settings.machine = c
                                } label: {
                                    Circle()
                                        .fill(Color(uiColor: c.palette.enamel))
                                        .overlay(Circle().stroke(Color(uiColor: c.palette.trim), lineWidth: 2))
                                        .overlay(Circle().stroke(Color.primary, lineWidth: store.settings.machine == c ? 3 : 0).padding(-5))
                                        .frame(width: 34, height: 34)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(c.name)
                            }
                        }
                        .padding(.vertical, 4)
                        Text(store.settings.machine.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Picker(L.t("纸张", "Paper"), selection: $store.settings.paper) {
                        ForEach(PaperTone.allCases) { Text($0.name).tag($0) }
                    }
                }

                Section {
                    Picker(L.t("纸张大小", "Paper size"), selection: formatBinding(\.paper)) {
                        Text("A4").tag(PaperSize.a4)
                        Text("Letter").tag(PaperSize.letter)
                    }
                    Picker(L.t("字号", "Type"), selection: formatBinding(\.pitch)) {
                        Text(L.t("Pica · 每英寸 10 字", "Pica · 10 per inch")).tag(Pitch.pica)
                        Text(L.t("Elite · 每英寸 12 字", "Elite · 12 per inch")).tag(Pitch.elite)
                    }
                    Picker(L.t("行距", "Line spacing"), selection: formatBinding(\.spacing)) {
                        Text(L.t("单倍", "Single")).tag(LineSpacing.single)
                        Text(L.t("1.5 倍", "1½")).tag(LineSpacing.oneHalf)
                        Text(L.t("双倍", "Double")).tag(LineSpacing.double)
                    }
                } header: {
                    Text(L.t("这份稿件的格式", "This manuscript's format"))
                } footer: {
                    Text(L.t("改了以后，整份稿件会按新格式重新打一遍。", "Changing these retypes the whole manuscript in the new layout."))
                }

                Section(L.t("小技巧", "Tips")) {
                    tip("hand.draw", L.t("拖动纸张可以往回看，双击纸张看整页。", "Drag the paper to read back; double-tap it to see the whole page."))
                    tip("bell", L.t("离右边还剩几格时铃会响，打完这个词就该换行了。", "The bell rings a few spaces before the margin: finish the word, then return."))
                    tip("printer", L.t("点右上角的打印机，把稿件导出成打字机打出来的 PDF。", "Tap the printer to export the manuscript as a typewritten PDF."))
                }
            }
            .navigationTitle(L.t("设置", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("完成", "Done")) { dismiss() }
                }
            }
        }
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.callout)
        } icon: {
            Image(systemName: symbol)
        }
    }

    private func formatBinding<T>(_ key: WritableKeyPath<PageFormat, T>) -> Binding<T> {
        Binding(get: { store.manuscript.format[keyPath: key] }, set: {
            var f = store.manuscript.format
            f[keyPath: key] = $0
            store.setFormat(f)
        })
    }
}

extension PaperTone {
    var name: String {
        switch self {
        case .white: return L.t("白纸", "White")
        case .cream: return L.t("米色纸", "Cream")
        case .aged: return L.t("旧纸", "Aged")
        }
    }
}
