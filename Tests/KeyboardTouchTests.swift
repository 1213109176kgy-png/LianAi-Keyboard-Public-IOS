import XCTest
import UIKit
import LianAiCore
@testable import LianAiKeyboard

@MainActor
final class KeyboardTouchTests: XCTestCase {
  func testNewKeyboardStartsLightAndManualThemeSurvivesReload() throws {
    let suite = "keyboard.theme.tests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = SharedStore(defaults: defaults)
    XCTAssertEqual(first.settings.theme, "亮色模式")
    for theme in ["暗黑模式", "自适应系统", "亮色模式"] {
      first.settings.theme = theme
      let newKeyboard = SharedStore(defaults: defaults)
      newKeyboard.reload()
      XCTAssertEqual(newKeyboard.settings.theme, theme)
    }
  }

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
    for name in ["MNO", "a", "空格", "⌫", "符", "发送"] {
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
    defer { window.isHidden = true }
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
  func testLongEnglishCandidateFollowsEditsWithoutInterruptingManualReview() throws {
    for viewport: CGFloat in [240, 320] {
      let strip = KeyboardChoiceStrip(spacing: 8)
      strip.frame = CGRect(x: 0, y: 0, width: viewport, height: 44)
      var output = ""
      func update(_ text: String, suggestion: String = "other") {
        strip.update([text, suggestion], followFirstTail: true, make: { title in
          InputKey(title, background: .white, foreground: .black) {}
        }) { key, index in
          key.pressed = { output += index == 0 ? text : suggestion }
          return index == 0 ? max(44, CGFloat(text.count) * 12) : 60
        }
        strip.setNeedsLayout()
        strip.layoutIfNeeded()
      }
      let original = String(repeating: "wm", count: 30)
      update(original)
      let line = try XCTUnwrap(strip.scroll.subviews.compactMap { $0 as? UIStackView }.first)
      let first = try XCTUnwrap(line.arrangedSubviews.first as? InputKey)
      func assertTail(line: UInt = #line) {
        let end = first.convert(first.bounds, to: strip.scroll).maxX
        XCTAssertGreaterThan(first.bounds.width, viewport, line: line)
        XCTAssertEqual(strip.scroll.contentOffset.x, end - viewport, accuracy: 1, line: line)
      }
      assertTail()
      strip.scroll.setContentOffset(.zero, animated: false)
      strip.setNeedsLayout()
      strip.layoutIfNeeded()
      update(original)
      update(original, suggestion: "replacement")
      XCTAssertEqual(strip.scroll.contentOffset.x, 0, accuracy: 1,
                     "相同原文的重绘或其他候选更新不能打断手动回看")
      first.sendActions(for: .touchDown)
      XCTAssertTrue(strip.scroll.touchesShouldCancel(in: first))
      first.sendActions(for: .touchCancel)
      XCTAssertEqual(output, "", "回看滑动必须可取消候选触摸，不能上屏")
      update(original + "x")
      assertTail()
      strip.scroll.setContentOffset(.zero, animated: false)
      update(original)
      assertTail()
      update("hi")
      XCTAssertLessThan(first.bounds.width, viewport)
      XCTAssertEqual(strip.scroll.contentOffset.x, 0, accuracy: 1, "缩短到视口以内应恢复原点")
      XCTAssertEqual(output, "")
    }
  }

  func testChineseAndShortCandidatesKeepTheirExistingScrollBehavior() {
    let strip = KeyboardChoiceStrip(spacing: 8)
    strip.frame = CGRect(x: 0, y: 0, width: 240, height: 44)
    func update(_ titles: [String], follow: Bool = false) {
      strip.update(titles, followFirstTail: follow, make: { title in
        InputKey(title, background: .white, foreground: .black) {}
      }) { _, index in CGFloat(max(44, titles[index].count * 18)) }
      strip.setNeedsLayout()
      strip.layoutIfNeeded()
    }
    let longChinese = String(repeating: "你好", count: 20)
    update([longChinese, "您好"])
    XCTAssertEqual(strip.scroll.contentOffset.x, 0, accuracy: 1, "中文长候选不能自动跳到末尾")
    strip.scroll.setContentOffset(CGPoint(x: 40, y: 0), animated: false)
    update([longChinese, "您好"])
    XCTAssertEqual(strip.scroll.contentOffset.x, 40, accuracy: 1)
    update([longChinese + "吗", "您好"])
    XCTAssertEqual(strip.scroll.contentOffset.x, 0, accuracy: 1, "中文候选改变保持原先回到开头的行为")
    update(["hi", String(repeating: "suggestion", count: 8)], follow: true)
    XCTAssertGreaterThan(strip.scroll.contentSize.width, strip.scroll.bounds.width)
    XCTAssertEqual(strip.scroll.contentOffset.x, 0, accuracy: 1, "首个英文短词不跟随后方很长的补全词")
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

@MainActor
final class KeyboardDraftViewTests: XCTestCase {
  func testDraftBlinkFollowsInsertionPointAndStopsWhenDetached() async throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 120))
    let view = KeyboardDraftView(frame: window.bounds)
    window.addSubview(view)
    view.display("│请输入", caret: 0, color: .gray)
    view.layoutIfNeeded()
    XCTAssertFalse(view.cursor.isHidden)
    let start = view.cursor.frame.minX
    view.display("你好│", caret: 2, color: .black)
    view.layoutIfNeeded()
    XCTAssertGreaterThan(view.cursor.frame.minX, start)
    if !UIAccessibility.isReduceMotionEnabled {
      XCTAssertNotNil(view.cursor.layer.animation(forKey: "blink"))
    }
    view.removeFromSuperview()
    XCTAssertNil(view.cursor.layer.animation(forKey: "blink"))
  }
  private func point(atCharacter index: Int, in view: KeyboardDraftView) throws -> CGPoint {
    let text = view.scroll.text ?? ""
    let offset = text.prefix(index).utf16.count
    let position = try XCTUnwrap(view.scroll.position(from: view.scroll.beginningOfDocument, offset: offset))
    let rect = view.scroll.caretRect(for: position)
    return view.scroll.convert(CGPoint(x: rect.midX, y: rect.midY), to: view)
  }

  func testSameHorizontalPositionOnDifferentLinesTargetsDifferentCharacters() throws {
    let view = KeyboardDraftView(frame: CGRect(x: 0, y: 0, width: 240, height: 64))
    view.display("abc\ndef\nghi│", caret: 11, color: .black)
    view.layoutIfNeeded()
    let first = try point(atCharacter: 0, in: view)
    let second = try point(atCharacter: 4, in: view)
    let third = try point(atCharacter: 8, in: view)
    XCTAssertEqual(first.x, second.x, accuracy: 1)
    XCTAssertEqual(second.x, third.x, accuracy: 1)
    XCTAssertLessThan(first.y, second.y)
    XCTAssertLessThan(second.y, third.y)
    XCTAssertEqual(view.insertionIndex(at: first), 0)
    XCTAssertEqual(view.insertionIndex(at: second), 4,
                   "相同横坐标点第二行必须定位第二行，不能跳到全文开头")
    XCTAssertEqual(view.insertionIndex(at: third), 8)
  }

  func testLongDraftRevealsCaretAndCanScrollBackWithoutLosingText() throws {
    let view = KeyboardDraftView(frame: CGRect(x: 0, y: 0, width: 240, height: 48))
    let original = (1...12).map { "第\($0)行：今天也要好好聊天。" }.joined(separator: "\n")
    view.display(original + "│", caret: original.count, color: .black)
    view.layoutIfNeeded()
    XCTAssertEqual(view.scroll.text, original + "│", "超过三行也必须保留全文")
    XCTAssertGreaterThan(view.scroll.contentSize.height, view.scroll.bounds.height)
    XCTAssertGreaterThan(view.scroll.contentOffset.y, 0)
    let caret = try point(atCharacter: original.count, in: view)
    XCTAssertTrue(view.bounds.contains(caret), "长草稿当前光标必须滚动到可见位置")
    view.scroll.setContentOffset(.zero, animated: false)
    view.layoutIfNeeded()
    XCTAssertEqual(view.scroll.contentOffset.y, 0, accuracy: 1)
    let start = try point(atCharacter: 0, in: view)
    XCTAssertTrue(view.bounds.contains(start))
    XCTAssertEqual(view.insertionIndex(at: start), 0, "手动滚回开头后应可定位并继续编辑")
    view.display(original + "│", caret: original.count, color: .systemPink)
    view.layoutIfNeeded()
    XCTAssertEqual(view.scroll.contentOffset.y, 0, accuracy: 1,
                   "内容和光标未变化的刷新不能打断用户回看草稿")
  }

  func testEmojiAndVisibleCaretUseOriginalCharacterIndices() throws {
    let view = KeyboardDraftView(frame: CGRect(x: 0, y: 0, width: 240, height: 64))
    let original = "A👩🏽‍💻B\nC🇨🇳D"
    let caret = 2
    let split = original.index(original.startIndex, offsetBy: caret)
    let rendered = String(original[..<split]) + "│" + String(original[split...])
    view.display(rendered, caret: caret, color: .black)
    view.layoutIfNeeded()
    for expected in [0, 1, 2, 3, 4, 5, 6, 7] {
      let displayed = expected > caret ? expected + 1 : expected
      let point = try point(atCharacter: displayed, in: view)
      XCTAssertEqual(view.insertionIndex(at: point), expected,
                     "Emoji的多个UTF-16单元和显示光标不能增加原文字符下标")
    }
    let afterCursor = try point(atCharacter: caret + 1, in: view)
    XCTAssertEqual(view.insertionIndex(at: afterCursor), caret)
  }

  func testPlaceholderHasNoEditableInsertionPoint() {
    let view = KeyboardDraftView(frame: CGRect(x: 0, y: 0, width: 240, height: 64))
    view.display("输入你想说的话", caret: nil, color: .gray)
    view.layoutIfNeeded()
    XCTAssertNil(view.insertionIndex(at: CGPoint(x: 20, y: 12)))
  }
}
