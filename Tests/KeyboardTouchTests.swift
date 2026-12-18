import XCTest
import UIKit
@testable import LianAiKeyboard

@MainActor
final class KeyboardTouchTests: XCTestCase {
  func testRepeatedPressAndCancellationRestoreKeyColor() {
    // Sample the key face above the title. Rendering the model layer ignores
    // the brief fade after release and checks its final color without sleeps.
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
    func keyFace(_ key: InputKey) -> Data {
      renderer.pngData { context in
        context.cgContext.translateBy(x: -32, y: -4)
        key.layer.render(in: context.cgContext)
      }
    }
    for name in ["MNO", "a", "空格", "发送"] {
      var count = 0
      let key = InputKey(name, background: .white, foreground: .black) { count += 1 }
      key.activatesOnTouchDown = name == "MNO" || name == "a"
      if name == "发送" { key.applyGradient([.systemPink, .orange]) }
      key.frame = CGRect(x: 0, y: 0, width: 64, height: 48)
      key.layoutIfNeeded()
      let idle = keyFace(key)
      for end in [UIControl.Event.touchCancel, .touchUpOutside, .touchUpInside] {
        key.isHighlighted = true
        key.sendActions(for: .touchDown)
        XCTAssertNotEqual(keyFace(key), idle, "\(name) 按下时键面应变色")
        key.isHighlighted = false
        key.sendActions(for: end)
        XCTAssertEqual(keyFace(key), idle, "\(name) 松开或取消后应恢复原色")
      }
      XCTAssertEqual(count, key.activatesOnTouchDown ? 3 : 1, "\(name) 不得重复输入或误触发")
    }
  }

  func testLetterCommitsOnContactOnceAndWorksForAccessibility() {
    var output = ""
    let key = InputKey("a", background: .white, foreground: .black) { output += "a" }
    key.activatesOnTouchDown = true
    key.sendActions(for: .touchDown)
    XCTAssertEqual(output, "a", "触摸落下即输入，不等待手指抬起")
    key.sendActions(for: .touchUpInside)
    XCTAssertEqual(output, "a", "松开不得重复输入")
    key.sendActions(for: .touchDown)
    key.sendActions(for: .touchCancel)
    XCTAssertEqual(output, "aa")
    XCTAssertTrue(key.accessibilityActivate())
    XCTAssertEqual(output, "aaa")
    XCTAssertTrue(key.gestureRecognizers?.contains { ($0 as? UILongPressGestureRecognizer)?.minimumPressDuration == 0.42 } != true)
  }
  func testOverlappingLetterContactsKeepTouchDownOrderWithReverseRelease() {
    var output = ""
    let first = InputKey("n", background: .white, foreground: .black) { output += "n" }
    let second = InputKey("i", background: .white, foreground: .black) { output += "i" }
    first.activatesOnTouchDown = true
    second.activatesOnTouchDown = true
    for _ in 0..<40 {
      first.sendActions(for: .touchDown)
      second.sendActions(for: .touchDown)
      second.sendActions(for: .touchUpInside)
      first.sendActions(for: .touchUpInside)
    }
    XCTAssertEqual(output, String(repeating: "ni", count: 40),
                   "交叠快输按落指顺序输入，逆序抬手不得换序或重复")
    first.sendActions(for: .touchDown)
    first.sendActions(for: .touchCancel)
    first.sendActions(for: .touchDown)
    first.sendActions(for: .touchUpInside)
    XCTAssertEqual(output, String(repeating: "ni", count: 40) + "nn",
                   "落指已提交的字母取消后不重复，后续按键仍可输入")
  }

  func testDeleteRepeatStopsWhenKeyIsRemovedFromWindow() async throws {
    var count = 0
    let key = InputKey("⌫", background: .white, foreground: .black) {}
    key.enableDeleteRepeat { count += 1; return true }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
    window.addSubview(key)
    XCTAssertNotNil(key.window)
    // Start the same repeating action as the long-press recognizer; this tests
    // keyboard dismissal independently of UIKit's gesture timing.
    key.holdAction?()
    let deadline = ProcessInfo.processInfo.systemUptime + 1
    while count == 0 && ProcessInfo.processInfo.systemUptime < deadline {
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTAssertGreaterThan(count, 0)
    key.removeFromSuperview()
    let stopped = count
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(count, stopped, "键盘消失后长按删除必须停止，不能继续删除宿主内容")
  }

  func testSpaceAndScrollableChoicesWaitForReleaseAndCancelSafely() {
    var count = 0
    let key = InputKey("空格", background: .white, foreground: .black) { count += 1 }
    key.holdAction = {}
    XCTAssertEqual(key.gestureRecognizers?.filter { ($0 as? UILongPressGestureRecognizer)?.minimumPressDuration == 0.42 }.count, 1)
    key.sendActions(for: .touchDown)
    XCTAssertEqual(count, 0, "保留长按语音，不在按下时提前插入空格")
    key.sendActions(for: .touchCancel)
    XCTAssertEqual(count, 0)
    key.sendActions(for: .touchDown)
    key.sendActions(for: .touchUpInside)
    XCTAssertEqual(count, 1)
    key.holdAction = nil
    XCTAssertTrue(key.gestureRecognizers?.contains { ($0 as? UILongPressGestureRecognizer)?.minimumPressDuration == 0.42 } != true)
  }
  func testChangingCandidatesReusesButtonsWithFreshActionsAndCanShrink() {
    let strip = KeyboardChoiceStrip(spacing: 8)
    var output = ""
    var created = 0
    func update(_ titles: [String]) {
      strip.update(titles, make: { title in
        created += 1
        return InputKey(title, background: .white, foreground: .black) {}
      }) { key, index in
        key.pressed = { output += titles[index] }
        return 44
      }
    }
    update(["你", "好", "吗"])
    let line = strip.scroll.subviews.compactMap { $0 as? UIStackView }.first!
    let first = line.arrangedSubviews[0] as! InputKey
    update(["你好", "您好"])
    XCTAssertEqual(created, 3)
    XCTAssertTrue(first === line.arrangedSubviews[0])
    first.sendActions(for: .touchDown)
    XCTAssertEqual(output, "", "滚动候选不得在落指时上屏")
    first.sendActions(for: .touchUpInside)
    XCTAssertEqual(output, "你好", "复用按钮必须选择新候选，不得保留旧闭包")
    XCTAssertTrue(line.arrangedSubviews[2].isHidden)
    update(["甲", "乙", "丙", "丁"])
    XCTAssertEqual(created, 4)
    XCTAssertFalse(line.arrangedSubviews[2].isHidden)
    XCTAssertFalse(strip.scroll.delaysContentTouches)
    XCTAssertTrue(strip.scroll.touchesShouldCancel(in: first), "立即触摸后，滑动仍必须能取消候选按钮")
  }
}
