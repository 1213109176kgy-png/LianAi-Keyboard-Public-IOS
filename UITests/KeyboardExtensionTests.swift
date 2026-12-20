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
    XCTAssertEqual(permission.value as? String, "0")
    // The permission change can terminate the host. Relaunch with the same
    // preview environment rather than activating an unconfigured home screen.
    app.launch()
    let input = app.textViews["trialInput"]
    XCTAssertTrue(app.buttons["试用键盘"].waitForExistence(timeout: 10), app.debugDescription)
    app.buttons["试用键盘"].tap()
    let welcome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if welcome.waitForExistence(timeout: 2) { welcome.tap() }
    let nineKey = app.buttons["t9Key.6"]
    for _ in 0..<2 {
      if nineKey.waitForExistence(timeout: 6) { break }
      let next = app.buttons.matching(
        NSPredicate(format: "label IN %@", ["Next keyboard", "下一个键盘", "下一键盘"])
      ).firstMatch
      if next.waitForExistence(timeout: 5), !nineKey.exists { next.press(forDuration: 1) }
      let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘"))
        .firstMatch
      if !nineKey.exists, choice.waitForExistence(timeout: 5), choice.isHittable { choice.tap() }
    }
    XCTAssertTrue(nineKey.waitForExistence(timeout: 25), app.debugDescription)
    XCTAssertTrue(nineKey.isHittable)
    app.buttons["keyboardMode.超会说"].tap()
    app.buttons["aiDraftGenerate"].tap()
    XCTAssertTrue(app.staticTexts["开启「允许完全访问」"].waitForExistence(timeout: 5))
    capture("超会说-完全访问提示", app)
    app.buttons["keyboardPromptDismiss"].tap()
    XCTAssertTrue(app.buttons["aiDraftGenerate"].waitForExistence(timeout: 4))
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
