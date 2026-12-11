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
  private func chooseKeyboard(_ app: XCUIApplication, until destination: XCUIElement) {
    let keyboard = app.buttons["keyboardMode.键盘"]
    if destination.exists || (keyboard.waitForExistence(timeout: 3) && keyboard.isHittable) { return }
    let continueButton = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if continueButton.exists { continueButton.tap() }
    let next = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next keyboard", "下一个键盘", "下一键盘"])).firstMatch
    if !next.waitForExistence(timeout: 5) {
      if destination.exists || keyboard.exists { return }
      XCTFail("找不到输入法切换键：" + app.debugDescription)
      return
    }
    next.press(forDuration: 1)
    let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘")).firstMatch
    XCTAssertTrue(choice.waitForExistence(timeout: 3), app.debugDescription)
    choice.tap()
  }
  func testAddKeyboardEntryOpensSettingsAndRemainsAvailableAfterReturn() {
    let app = XCUIApplication()
    app.launch()
    let add = app.buttons["keyboardSetupSettings"]
    XCTAssertTrue(add.waitForExistence(timeout: 12))
    XCTAssertEqual(add.label, "去添加恋爱键盘")
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    add.tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    app.activate()
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    XCTAssertEqual(add.label, "去添加恋爱键盘")
    XCTAssertTrue(app.buttons["keyboardSetupActivate"].exists)
    app.buttons["keyboardSetupClose"].tap()

    let homeAdd = app.buttons["homeAddKeyboard"]
    if !homeAdd.isHittable { app.swipeUp() }
    homeAdd.tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    app.activate()
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "添加恋爱键盘")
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
    let accessStep = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
      "keyboardSetupStatus", "允许完全访问")).firstMatch
    app.buttons["keyboardSetupActivate"].tap()
    chooseKeyboard(app, until: accessStep)
    XCTAssertTrue(accessStep.waitForExistence(timeout: 10), app.debugDescription)
    app.buttons["keyboardSetupSettings"].tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    _ = accessSwitch(settings)
    app.activate()
    app.buttons["keyboardSetupActivate"].tap()
    let denied = app.staticTexts["已切换到恋爱键盘，但「允许完全访问」还未开启。"]
    chooseKeyboard(app, until: denied)
    XCTAssertTrue(denied.waitForExistence(timeout: 10), app.debugDescription)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "允许完全访问")
    app.buttons["keyboardSetupSettings"].tap()
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 8))
    let permission = accessSwitch(settings)
    let inner = permission.descendants(matching: .switch).firstMatch
    if inner.exists { inner.tap() } else { permission.tap() }
    let allow = settings.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "Allow"])).firstMatch
    if allow.waitForExistence(timeout: 3) { allow.tap() }
    XCTAssertEqual(permission.value as? String, "1")
    // Relaunch also verifies recovery if the containing app was terminated while
    // Settings changed the keyboard's access. Do not depend on a suspended process.
    app.launch()
    app.buttons["keyboardSetupActivate"].tap()
    let switchStep = app.staticTexts["切换到恋爱键盘"]
    chooseKeyboard(app, until: switchStep)
    XCTAssertTrue(switchStep.waitForExistence(timeout: 10))
    app.buttons["keyboardSetupActivate"].tap()
    chooseKeyboard(app, until: app.buttons["keyboardSetupContinueToAI"])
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
