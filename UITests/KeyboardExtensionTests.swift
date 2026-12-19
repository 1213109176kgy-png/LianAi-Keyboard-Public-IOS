import XCTest
import UIKit

@MainActor
extension XCUIApplication {
  // An accessibility snapshot on a loaded simulator can outlive the polling
  // interval. Assert the exact observed string, and log any slow read separately.
  func assertTrialText(_ expected: String, file: StaticString = #filePath, line: UInt = #line,
                       matching: ((String) -> Bool)? = nil) {
    let input = textViews["trialInput"]
    guard input.exists || input.waitForExistence(timeout: 6) else {
      XCTFail("找不到试用输入框", file: file, line: line)
      return
    }
    let start = ProcessInfo.processInfo.systemUptime
    var value = ""
    repeat {
      value = input.value as? String ?? ""
      let elapsed = ProcessInfo.processInfo.systemUptime - start
      if matching?(value) ?? (value == expected) {
        if elapsed > 1 { print("HOST_TEXT_SNAPSHOT line=\(line) wait_seconds=\(elapsed)") }
        return
      }
      if elapsed >= 6 { break }
      RunLoop.current.run(until: Date().addingTimeInterval(0.06))
    } while true
    let frame = XCTAttachment(screenshot: screenshot())
    frame.name = "输入框不符-第\(line)行"
    frame.lifetime = .keepAlways
    XCTContext.runActivity(named: "输入框核对失败") { $0.add(frame) }
    XCTFail("预期「\(expected)」，实际「\(value)」", file: file, line: line)
  }
}

@MainActor
final class KeyboardExtensionTests: XCTestCase {
  func testSystemKeyboardCanBeEnabledAndInsertChinese() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["LIANAI_PREVIEW_PAGE"] = "test"
    app.launch()
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    settings.launch()
    let permission = KeyboardTestSettings.accessSwitch(settings)
    KeyboardTestSettings.grantAccess(permission, in: settings)
    // The permission change can terminate the host. Relaunch with the same
    // preview environment rather than activating an unconfigured home screen.
    app.launch()
    let input = app.textViews["trialInput"]
    XCTAssertTrue(app.buttons["试用键盘"].waitForExistence(timeout: 10), app.debugDescription)
    app.buttons["试用键盘"].tap()
    let welcome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if welcome.waitForExistence(timeout: 2) { welcome.tap() }
    let visible = NSPredicate(format: "exists == true AND hittable == true")
    if XCTWaiter.wait(
      for: [XCTNSPredicateExpectation(predicate: visible, object: app.buttons["帮你回"])], timeout: 3)
      != .completed
    {
      let next = app.buttons.matching(
        NSPredicate(format: "label IN %@", ["Next keyboard", "下一个键盘", "下一键盘"])
      ).firstMatch
      if next.exists { next.press(forDuration: 1) }
      let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘"))
        .firstMatch
      if choice.exists { choice.tap() }
    }
    XCTAssertEqual(
      XCTWaiter.wait(
        for: [XCTNSPredicateExpectation(predicate: visible, object: app.buttons["MNO"])],
        timeout: 10), .completed, app.debugDescription)
    app.buttons["MNO"].tap()
    app.buttons["GHI"].tap()
    XCTAssertTrue(app.buttons["你"].waitForExistence(timeout: 5))
    assertCandidateTextIsReadable(app.buttons["你"])
    capture("系统键盘-九键拼音与候选", app)
    app.buttons["你"].tap()
    XCTAssertTrue(input.waitForExistence(timeout: 3))
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "你"), object: input)], timeout: 5), .completed, app.debugDescription)
    capture("系统键盘-九键中文上屏", app)
    app.buttons["keyboardLanguageSwitch"].tap()
    for letter in ["h", "e", "l", "l"] { app.buttons[letter].tap() }
    XCTAssertTrue(app.buttons["hello"].waitForExistence(timeout: 3))
    assertCandidateTextIsReadable(app.buttons["hello"])
    app.buttons["hello"].tap()
    app.assertTrialText("你hello")
    capture("系统键盘-英文补全", app)
    for letter in ["h", "i"] { app.buttons[letter].tap() }
    app.buttons["空格"].tap()
    app.assertTrialText("你hellohi ")
    if !app.buttons["帮你回"].isHittable && app.buttons["×"].exists { app.buttons["×"].tap() }
    app.buttons["帮你回"].tap()
    XCTAssertTrue(app.buttons["+  粘贴TA的话"].exists)
    capture("系统键盘-帮你回", app)
    app.buttons["超会说"].tap()
    for letter in ["h", "i"] { app.buttons[letter].tap() }
    XCTAssertFalse((input.value as? String ?? "").hasSuffix("hi"), "草稿不能写入宿主")
    let hostBeforeEnter = input.value as? String
    XCTAssertTrue(app.buttons["keyboardMode.键盘"].isHittable, "草稿英文候选不能遮住模式切换")
    app.buttons["keyboardEnter"].tap()
    XCTAssertEqual(input.value as? String, hostBeforeEnter, "超会说换行只写入内部草稿")
    capture("系统键盘-超会说草稿", app)
    app.buttons["keyboardMode.键盘"].tap()
    XCTAssertTrue(app.buttons["帮你回"].isHittable)
    app.buttons["符"].tap()
    app.buttons["›"].tap()
    app.buttons["›"].tap()
    XCTAssertTrue(app.buttons["——"].waitForExistence(timeout: 3))
    app.buttons["——"].tap()
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH %@", "——"), object: input)], timeout: 3), .completed)
    capture("系统键盘-中文符号第三页", app)
    app.buttons["keyboardSymbolsReturn"].tap()
    app.buttons["keyboardLanguageSwitch"].tap()
    XCTAssertTrue(app.buttons["t9Key.6"].waitForExistence(timeout: 3))
    app.buttons["^_^"].tap()
    XCTAssertTrue(app.buttons["QAQ"].waitForExistence(timeout: 3))
    app.buttons["t9Key.4"].tap()
    XCTAssertFalse(app.buttons["QAQ"].exists, "继续打字时应收起颜文字栏")
    app.buttons["^_^"].tap()
    XCTAssertTrue(app.buttons["QAQ"].waitForExistence(timeout: 3))
    app.buttons["QAQ"].tap()
    app.buttons["123"].tap()
    XCTAssertEqual(app.buttons.matching(identifier: "keyboardEnter").count, 1, "数字面板只能有一个跨行发送键")
    capture("系统键盘-数字面板", app)
    app.buttons["拼音"].tap()
    app.buttons["☺"].tap()
    app.buttons["›"].tap()
    XCTAssertTrue(app.buttons["2/2"].exists, "常用表情必须包含完整40项")
    XCTAssertTrue(app.buttons["😁"].exists)
    let beforeEmoji = input.value as? String ?? ""
    app.buttons["😁"].tap()
    app.assertTrialText(beforeEmoji + "😁")
    app.buttons["⌫"].tap()
    app.assertTrialText(beforeEmoji)
    capture("系统键盘-常用表情第二页", app)
    // Both the host navigation bar and the emoji panel have a Back button.
    app.otherElements["keyboardContent"].buttons["返回"].tap()
    XCTAssertTrue(app.buttons["t9Key.6"].waitForExistence(timeout: 6))
    app.assertTrialText(beforeEmoji)
    XCUIDevice.shared.orientation = .landscapeLeft
    defer { XCUIDevice.shared.orientation = .portrait }
    let rotationDeadline = ProcessInfo.processInfo.systemUptime + 10
    let grid = app.otherElements["keyboardTypingKeys"]
    while ProcessInfo.processInfo.systemUptime < rotationDeadline {
      if grid.exists, grid.frame.width > grid.frame.height * 2, app.buttons["t9Key.6"].isHittable { break }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    XCTAssertGreaterThan(grid.frame.width, grid.frame.height * 2, "等待横屏键区完成布局")
    XCTAssertTrue(app.buttons["t9Key.6"].isHittable)
    app.buttons["t9Key.6"].tap()
    app.buttons["t9Key.4"].tap()
    let ni = app.scrollViews["keyboardCandidateScroll"].buttons["你"]
    XCTAssertTrue(ni.waitForExistence(timeout: 5))
    capture("系统键盘-横屏九键", app)
    ni.tap()
    app.assertTrialText(beforeEmoji + "你")
    app.buttons["⌫"].tap()
    app.assertTrialText(beforeEmoji)
  }
  private func assertCandidateTextIsReadable(_ candidate: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    // Existence and hit testing also pass when UIKit's scroll edge effect blurs
    // a short candidate strip. Check the rendered foreground contrast as well.
    guard let image = candidate.screenshot().image.cgImage else {
      XCTFail("无法读取候选字截图", file: file, line: line)
      return
    }
    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let readable = pixels.withUnsafeMutableBytes { bytes -> Int in
      guard let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
      ) else { return 0 }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      let rgba = bytes.bindMemory(to: UInt8.self)
      return stride(from: 0, to: rgba.count, by: 4).reduce(0) { count, index in
        count + (rgba[index + 3] > 240 && max(rgba[index], rgba[index + 1], rgba[index + 2]) < 110 ? 1 : 0)
      }
    }
    XCTAssertGreaterThan(Double(readable) / Double(max(1, width * height)), 0.003,
      "候选字必须有清晰的深色笔画，不能只存在于无障碍树中", file: file, line: line)
  }
  private func capture(_ name: String, _ app: XCUIApplication) {
    let image = XCTAttachment(screenshot: app.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }
}
