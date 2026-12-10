import XCTest

@MainActor
final class KeyboardSetupFlowTests: XCTestCase {
  nonisolated override func setUpWithError() throws { continueAfterFailure = false }
  private func capture(_ name: String, _ app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
  }
  private func accessSwitch(_ settings: XCUIApplication) -> XCUIElement {
    func find(_ labels: [String]) -> XCUIElement {
      settings.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", labels)).firstMatch
    }
    if settings.searchFields.firstMatch.exists {
      let cancel = settings.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
      if cancel.exists { cancel.tap() }
    }
    for _ in 0..<10 {
      if settings.navigationBars["设置"].exists || settings.navigationBars["Settings"].exists { break }
      if settings.navigationBars.buttons.firstMatch.exists { settings.navigationBars.buttons.firstMatch.tap() }
    }
    let keyboards = settings.descendants(matching: .any).matching(identifier: "KEYBOARDS").firstMatch
    let generalBar = settings.navigationBars.matching(NSPredicate(format: "identifier IN %@", ["通用", "General"])).firstMatch
    let keyboardID = settings.descendants(matching: .any)
      .matching(identifier: "com.apple.settings.general.keyboard").firstMatch
    for _ in 0..<4 {
      if keyboards.exists { break }
      if !generalBar.exists {
        let root = settings.navigationBars.matching(NSPredicate(format: "identifier IN %@", ["设置", "Settings"])).firstMatch
        for _ in 0..<6 {
          if root.exists { break }
          let back = settings.navigationBars.buttons.firstMatch
          if back.exists { back.tap() }
        }
        let general = find(["通用", "General"])
        for _ in 0..<4 {
          if general.isHittable { break }
          settings.swipeDown()
        }
        general.tap()
        if !generalBar.waitForExistence(timeout: 3) { continue }
      }
      let keyboardLabel = find(["键盘", "Keyboard"])
      for _ in 0..<5 {
        if keyboardID.isHittable || keyboardLabel.isHittable { break }
        settings.swipeUp()
      }
      if keyboardID.isHittable { keyboardID.tap() }
      else if keyboardLabel.isHittable { keyboardLabel.tap() }
      if keyboards.waitForExistence(timeout: 4) { break }
    }
    XCTAssertTrue(keyboards.exists, settings.debugDescription)
    keyboards.tap()
    if !find(["恋爱键盘"]).exists {
      settings.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "添加新键盘", "Add New Keyboard")).firstMatch.tap()
      find(["恋爱键盘"]).tap()
    }
    find(["恋爱键盘"]).tap()
    let toggle = settings.switches.matching(NSPredicate(format: "label IN %@", ["允许完全访问", "Allow Full Access"])).firstMatch
    XCTAssertTrue(toggle.waitForExistence(timeout: 5), settings.debugDescription)
    return toggle
  }
  private func chooseKeyboard(_ app: XCUIApplication) {
    let keyboard = app.buttons["keyboardMode.键盘"]
    if app.buttons["keyboardVerifyAccess"].exists || (keyboard.waitForExistence(timeout: 3) && keyboard.isHittable) { return }
    let continueButton = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if continueButton.exists { continueButton.tap() }
    let next = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next keyboard", "下一个键盘", "下一键盘"])).firstMatch
    if !next.waitForExistence(timeout: 5) {
      if app.buttons["keyboardSetupContinueToAI"].exists || app.buttons["keyboardVerifyAccess"].exists { return }
      XCTFail("找不到输入法切换键：" + app.debugDescription)
      return
    }
    next.press(forDuration: 1)
    let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘")).firstMatch
    XCTAssertTrue(choice.waitForExistence(timeout: 3), app.debugDescription)
    choice.tap()
  }
  /// Run on an isolated, freshly installed simulator. No test flags or fake permissions.
  func testFirstLaunchSettingsRoundTripRealPermissionAndNoRepeat() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["keyboardSetupSettings"].waitForExistence(timeout: 12))
    capture("首次启动-自动设置引导", app)
    app.buttons["keyboardSetupClose"].tap()
    app.terminate(); app.launch()
    XCTAssertTrue(app.buttons["keyboardSetupSettings"].waitForExistence(timeout: 12))
    app.buttons["keyboardSetupSettings"].tap()
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    app.activate()
    XCTAssertTrue(app.staticTexts["keyboardSetupStatus"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "添加恋爱键盘")
    XCTAssertFalse(app.staticTexts["keyboardSetupComplete"].exists)
    capture("返回未启用-保持未完成", app)
    app.buttons["keyboardSetupClose"].tap()
    app.terminate(); app.launch()
    XCTAssertTrue(app.buttons["keyboardSetupSettings"].waitForExistence(timeout: 12))
    app.buttons["keyboardSetupSettings"].tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    let access = accessSwitch(settings)
    XCTAssertEqual(access.value as? String, "0", "全新模拟器应尚未授予完全访问")
    app.activate()
    app.buttons["已添加，继续"].tap()
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "允许完全访问")
    app.buttons["验证权限"].tap()
    app.buttons["keyboardSetupActivate"].tap()
    chooseKeyboard(app)
    let verify = app.buttons["keyboardVerifyAccess"]
    XCTAssertTrue(verify.waitForExistence(timeout: 10), app.debugDescription)
    verify.tap()
    XCTAssertTrue(app.staticTexts["已切换到恋爱键盘，但「允许完全访问」还未开启。"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["keyboardSetupComplete"].exists)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "允许完全访问")
    capture("已启用但未完全访问-保持未完成", app)
    app.buttons["返回检查完全访问"].tap()
    app.buttons["keyboardSetupSettings"].tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    let enabled = accessSwitch(settings)
    let inner = enabled.descendants(matching: .switch).firstMatch
    if inner.exists { inner.tap() } else { enabled.tap() }
    let allow = settings.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "Allow"])).firstMatch
    if allow.waitForExistence(timeout: 3) { allow.tap() }
    XCTAssertEqual(enabled.value as? String, "1")
    // Relaunch also verifies recovery if the containing app was terminated while
    // Settings changed the keyboard's access. Do not depend on a suspended process.
    app.launch()
    // The real keyboard records its Full Access receipt when it appears on return.
    if !app.staticTexts["keyboardSetupVerified"].waitForExistence(timeout: 8) {
      app.buttons["keyboardSetupActivate"].tap()
      chooseKeyboard(app)
      if verify.exists { verify.tap() }
    }
    XCTAssertTrue(app.buttons["keyboardSetupContinueToAI"].waitForExistence(timeout: 10))
    app.buttons["keyboardSetupContinueToAI"].tap()
    XCTAssertTrue(app.staticTexts["keyboardSetupComplete"].waitForExistence(timeout: 10), app.debugDescription)
    XCTAssertTrue(app.buttons["keyboardSetupSubscription"].exists)
    XCTAssertTrue(app.buttons["keyboardSetupModels"].exists)
    capture("第四步-AI开通入口", app)
    app.buttons["keyboardSetupFinish"].tap()
    app.terminate(); app.launch()
    XCTAssertTrue(app.buttons["我的"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["keyboardSetupSettings"].waitForExistence(timeout: 3))
    capture("再次打开-不重复提示", app)
  }
}
