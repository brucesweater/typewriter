import UIKit

/// An invisible text view that receives the phone keyboard (and any hardware keyboard), so pinyin
/// and every other input method work. The machine reads what lands here and types it onto paper.
final class InputSink: UITextView {
    /// Backspace pressed with nothing left in the sink.
    var onEmptyDelete: (() -> Void)?

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        autocorrectionType = .no
        spellCheckingType = .no
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        autocapitalizationType = .sentences
        inlinePredictionType = .no
        keyboardAppearance = .dark
        textColor = .clear
        tintColor = .clear
        backgroundColor = .clear
        isScrollEnabled = false
        alpha = 0.02
        inputAssistantItem.leadingBarButtonGroups = []
        inputAssistantItem.trailingBarButtonGroups = []
    }

    required init?(coder: NSCoder) { fatalError() }

    override func deleteBackward() {
        if text.isEmpty && markedTextRange == nil {
            onEmptyDelete?()
            return
        }
        super.deleteBackward()
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    /// Only paste: pasted text is typed out onto the paper by the machine.
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(paste(_:)) && UIPasteboard.general.hasStrings
    }
}
