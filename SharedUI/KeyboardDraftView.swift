import UIKit

/// Read-only text layout for the local draft. The keyboard remains responsible
/// for edits and the host keeps its first responder throughout.
@MainActor
final class KeyboardDraftView: UIView, UIEditMenuInteractionDelegate {
  let scroll = UITextView()
  let cursor = UIView()
  var onPaste: ((String) -> Void)?
  var onMenuPaste: (() -> Void)?
  private lazy var menu = UIEditMenuInteraction(delegate: self)
  private var caret: Int?
  private var displayedColor: UIColor?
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
    cursor.backgroundColor = .systemPink
    cursor.layer.cornerRadius = 1
    cursor.isUserInteractionEnabled = false
    cursor.isHidden = true
    scroll.addSubview(cursor)
    pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
    addInteraction(menu)
    addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(showMenu(_:))))
  }
  @objc private func showMenu(_ press: UILongPressGestureRecognizer) {
    guard press.state == .began else { return }
    menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: press.location(in: self)))
  }
  func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                           suggestedActions: [UIMenuElement]) -> UIMenu? {
    UIMenu(children: [UIAction(title: "粘贴", image: UIImage(systemName: "doc.on.clipboard")) { [weak self] _ in
      self?.onMenuPaste?()
    }])
  }
  override func paste(itemProviders: [NSItemProvider]) {
    guard let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
    provider.loadObject(ofClass: NSString.self) { [weak self] value, _ in
      guard let text = value as? String, !text.isEmpty else { return }
      Task { @MainActor [weak self] in
        guard let self, window != nil else { return }
        onPaste?(text)
      }
    }
  }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    blink()
  }
  private func blink() {
    cursor.layer.removeAnimation(forKey: "blink")
    guard window != nil, caret != nil, !UIAccessibility.isReduceMotionEnabled else { return }
    let animation = CAKeyframeAnimation(keyPath: "opacity")
    animation.values = [1, 1, 0, 0, 1]
    animation.keyTimes = [0, 0.46, 0.5, 0.96, 1]
    animation.duration = 1.1
    animation.repeatCount = .infinity
    cursor.layer.add(animation, forKey: "blink")
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func display(_ text: String, caret: Int?, color: UIColor) {
    let changed = text != scroll.text || self.caret != caret
    guard changed || displayedColor != color else { return }
    displayedColor = color
    if !changed && scroll.textStorage.length > 0 {
      let full = NSRange(location: 0, length: scroll.textStorage.length)
      scroll.textStorage.addAttribute(.foregroundColor, value: color, range: full)
    }
    self.caret = caret
    if changed { scroll.textColor = color; scroll.text = text }
    cursor.isHidden = caret == nil
    if let caret, caret < text.count {
      let offset = text.prefix(caret).utf16.count
      scroll.textStorage.addAttribute(.foregroundColor, value: UIColor.clear, range: NSRange(location: offset, length: 1))
    }
    guard changed else { return }
    blink()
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
      let rect = scroll.caretRect(for: position)
      cursor.frame = CGRect(x: rect.minX, y: rect.minY, width: 2, height: rect.height)
      scroll.bringSubviewToFront(cursor)
      scroll.scrollRectToVisible(rect, animated: false)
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
