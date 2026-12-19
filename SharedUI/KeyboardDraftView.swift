import UIKit

/// Read-only text layout for the local draft. The keyboard remains responsible
/// for edits and the host keeps its first responder throughout.
@MainActor
final class KeyboardDraftView: UIView {
  let scroll = UITextView()
  private var caret: Int?
  private var revealCaret = false
  override init(frame: CGRect) {
    super.init(frame: frame)
    isAccessibilityElement = true
    accessibilityTraits = .staticText
    scroll.accessibilityElementsHidden = true
    scroll.backgroundColor = .clear
    scroll.isEditable = false
    scroll.isSelectable = false
    scroll.textContainerInset = .zero
    scroll.textContainer.lineFragmentPadding = 0
    scroll.font = .systemFont(ofSize: 13)
    scroll.contentInsetAdjustmentBehavior = .never
    addSubview(scroll)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func display(_ text: String, caret: Int?, color: UIColor) {
    scroll.textColor = color
    guard text != scroll.text || self.caret != caret else { return }
    self.caret = caret
    scroll.text = text
    accessibilityLabel = text
    revealCaret = true
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if scroll.frame.size != bounds.size {
      scroll.frame = bounds
      revealCaret = true
    }
    guard revealCaret, !bounds.isEmpty else { return }
    revealCaret = false
    scroll.layoutIfNeeded()
    guard let caret else {
      scroll.setContentOffset(.zero, animated: false)
      return
    }
    let offset = scroll.text.prefix(caret).utf16.count
    if let position = scroll.position(from: scroll.beginningOfDocument, offset: offset) {
      scroll.scrollRectToVisible(scroll.caretRect(for: position), animated: false)
    }
  }

  func insertionIndex(at point: CGPoint) -> Int? {
    guard let caret, let position = scroll.closestPosition(to: convert(point, to: scroll)) else { return nil }
    let offset = scroll.offset(from: scroll.beginningOfDocument, to: position)
    let text = scroll.text ?? ""
    // UIKit uses UTF-16 offsets. Count whole Characters and omit the visible
    // cursor glyph so emoji and text following the cursor stay aligned.
    let end = String.Index(utf16Offset: offset, in: text)
    let index = text[..<end].count
    return index > caret ? index - 1 : index
  }
}
