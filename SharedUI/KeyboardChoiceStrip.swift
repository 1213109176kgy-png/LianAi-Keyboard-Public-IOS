import UIKit

/// A drag must cancel the button even when touch delivery starts immediately.
@MainActor
final class KeyboardStripScrollView: UIScrollView {
  override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

/// Reuses the same controls/constraints as composition changes. Choices still
/// activate on release so a horizontal swipe never commits a candidate.
@MainActor
final class KeyboardChoiceStrip: UIView {
  let scroll = KeyboardStripScrollView()
  private let line = UIStackView()
  private var buttons: [InputKey] = []
  private var widths: [NSLayoutConstraint] = []
  private var titles: [String] = []
  private var followsFirstTail = false
  private var revealFirstTail = false
  init(spacing: CGFloat) {
    super.init(frame: .zero)
    line.spacing = spacing
    scroll.delaysContentTouches = false
    scroll.showsHorizontalScrollIndicator = false
    if #available(iOS 26.0, *) {
      scroll.topEdgeEffect.isHidden = true
      scroll.bottomEdgeEffect.isHidden = true
      scroll.leftEdgeEffect.isHidden = true
      scroll.rightEdgeEffect.isHidden = true
    }
    scroll.translatesAutoresizingMaskIntoConstraints = false
    line.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scroll)
    scroll.addSubview(line)
    NSLayoutConstraint.activate([
      scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
      scroll.topAnchor.constraint(equalTo: topAnchor),
      scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
      line.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      line.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      line.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      line.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      line.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
    ])
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func layoutSubviews() {
    super.layoutSubviews()
    guard revealFirstTail, scroll.bounds.width > 0 else { return }
    // The stack's intrinsic widths and the scroll content size settle only
    // after layout. Consume the request once so a user's subsequent drag, or
    // a redraw of identical choices, cannot keep snapping back to the end.
    scroll.layoutIfNeeded()
    line.layoutIfNeeded()
    revealFirstTail = false
    guard let first = buttons.first, !first.isHidden else {
      scroll.setContentOffset(.zero, animated: false)
      return
    }
    let tail = first.convert(first.bounds, to: scroll).maxX
    let target = first.bounds.width > scroll.bounds.width
      ? min(max(0, tail - scroll.bounds.width), max(0, scroll.contentSize.width - scroll.bounds.width)) : 0
    scroll.setContentOffset(CGPoint(x: target, y: 0), animated: false)
  }
  func update(_ titles: [String], followFirstTail: Bool = false, make: (String) -> InputKey,
              configure: (InputKey, Int) -> CGFloat) {
    for index in titles.indices {
      if index == buttons.count {
        let button = make(titles[index])
        let width = button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)
        width.isActive = true
        buttons.append(button); widths.append(width)
        line.addArrangedSubview(button)
      }
      let button = buttons[index]
      if button.isHidden { button.isHidden = false; widths[index].isActive = true }
      if button.title(for: .normal) != titles[index] { button.setTitle(titles[index], for: .normal) }
      button.accessibilityLabel = titles[index]
      let width = configure(button, index)
      if widths[index].constant != width { widths[index].constant = width }
    }
    for index in titles.count..<buttons.count where !buttons[index].isHidden {
      widths[index].isActive = false
      buttons[index].isHidden = true
      buttons[index].pressed = nil
    }
    let changed = self.titles != titles
    let firstChanged = self.titles.first != titles.first
    let followChanged = followsFirstTail != followFirstTail
    if followFirstTail {
      if firstChanged || followChanged {
        revealFirstTail = true
        setNeedsLayout()
      }
    } else if changed || followChanged {
      revealFirstTail = false
      if scroll.contentOffset != .zero { scroll.setContentOffset(.zero, animated: false) }
    }
    self.titles = titles
    followsFirstTail = followFirstTail
  }
}
