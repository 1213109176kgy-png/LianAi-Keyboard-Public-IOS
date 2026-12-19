import XCTest

@MainActor
enum KeyboardTestSettings {
  static func accessSwitch(_ settings: XCUIApplication) -> XCUIElement {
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
  static func grantAccess(_ permission: XCUIElement, in settings: XCUIApplication) {
    if permission.value as? String == "1" { return }
    let inner = permission.descendants(matching: .switch).firstMatch
    if inner.exists { inner.tap() } else { permission.tap() }
    // The Settings cell itself also exposes an "Allow Full Access" button.
    // Never tap it to confirm a dialog: that can switch access back off.
    let confirm = NSPredicate(format: "label IN %@", ["允许", "Allow"])
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let deadline = ProcessInfo.processInfo.systemUptime + 12
    var accepted = false
    repeat {
      if !accepted {
        for host in [settings, springboard] {
          let alert = host.alerts.buttons.matching(confirm).firstMatch
          let sheet = host.sheets.buttons.matching(confirm).firstMatch
          // Some simulator runtimes expose the confirmation as a plain button.
          let allow = alert.exists ? alert : sheet.exists ? sheet : host.buttons.matching(confirm).firstMatch
          if allow.exists && allow.isHittable {
            allow.tap()
            accepted = true
            break
          }
        }
      }
      if (permission.value as? String) == "1" && (accepted || !settings.alerts.firstMatch.exists) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        if (permission.value as? String) == "1", !settings.alerts.firstMatch.exists,
           !springboard.alerts.firstMatch.exists { return }
      }
      RunLoop.current.run(until: Date().addingTimeInterval(0.12))
    } while ProcessInfo.processInfo.systemUptime < deadline
    XCTFail("系统未确认已开启完全访问。\n\(settings.debugDescription)")
  }
}

@MainActor
final class KeyboardSetupFlowTests: XCTestCase {
  nonisolated override func setUpWithError() throws { continueAfterFailure = false }

  private func capture(_ name: String, _ app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func tapFooter(_ id: String, in app: XCUIApplication) {
    let button = app.buttons[id]
    for _ in 0..<9 {
      if button.exists && button.isHittable { button.tap(); return }
      app.swipeUp()
    }
    XCTFail("找不到引导操作按钮 " + id)
  }

  func testReminderStepsNeverRequirePermissionAndShowSwitchIllustrations() {
    let app = XCUIApplication()
    app.launch()
    if !app.buttons["keyboardSetupClose"].waitForExistence(timeout: 10) {
      let home = app.buttons["homeAddKeyboard"]
      if !home.isHittable { app.swipeUp() }
      home.tap()
    }
    // The Settings shortcut returns to step one even after a prior walkthrough.
    if app.staticTexts["keyboardSetupStatus"].label != "添加恋爱键盘" {
      for _ in 0..<3 {
        if app.staticTexts["keyboardSetupStatus"].label == "添加恋爱键盘" { break }
        tapFooter("上一步", in: app)
      }
    }
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "添加恋爱键盘")
    XCTAssertFalse(app.buttons["keyboardSetupActivate"].exists)
    XCTAssertEqual(app.buttons["keyboardSetupNext"].label, "已完成，下一步")
    XCTAssertEqual(app.buttons["keyboardSetupSettings"].label, "立即前往设置")
    capture("第一步-添加键盘", app)
    tapFooter("keyboardSetupNext", in: app)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "允许完全访问")
    XCTAssertTrue(app.buttons["keyboardSetupSettings"].isHittable)
    XCTAssertEqual(app.buttons["keyboardSetupSettings"].label, "立即前往设置")
    capture("第二步-完全访问", app)
    tapFooter("上一步", in: app)
    tapFooter("keyboardSetupNext", in: app)
    XCTAssertFalse(app.buttons["keyboardSetupActivate"].exists)
    tapFooter("keyboardSetupNext", in: app)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "切换到恋爱键盘")
    XCTAssertTrue(app.textFields["keyboardSetupTrialInput"].exists)
    capture("第三步-地球键截图和箭头", app)
    let field = app.textFields["keyboardSetupTrialInput"]
    field.tap()
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 8), app.debugDescription)
    let welcome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if welcome.waitForExistence(timeout: 2) { welcome.tap() }
    field.typeText("hi")
    let complete = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ==[c] %@", "hi"), object: field)
    XCTAssertEqual(XCTWaiter.wait(for: [complete], timeout: 4), .completed)
    XCTAssertEqual((field.value as? String)?.lowercased(), "hi")
    capture("第三步-试打成功", app)
    field.typeText("\n")
    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    app.swipeUp()
    capture("第三步-选择恋爱键盘示意", app)
    tapFooter("keyboardSetupNext", in: app)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "按需开启 AI")
    XCTAssertFalse(app.buttons["keyboardSetupModels"].exists)
    XCTAssertEqual(app.buttons["keyboardSetupSubscription"].label, "订阅AI套餐")
    XCTAssertEqual(app.buttons["keyboardSetupFinish"].label, "已完成，开始使用")
    XCTAssertEqual(app.buttons["上一步"].frame.midY, app.buttons["keyboardSetupFinish"].frame.midY, accuracy: 2)
    capture("第四步-按需开启AI", app)
    tapFooter("keyboardSetupFinish", in: app)
    app.terminate()
    app.launch()
    XCTAssertTrue(app.buttons["我的"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["keyboardSetupClose"].exists)
  }

  func testSettingsEntryStillOpensSystemSettings() {
    let app = XCUIApplication()
    app.launch()
    if !app.buttons["keyboardSetupClose"].waitForExistence(timeout: 8) {
      let home = app.buttons["homeAddKeyboard"]
      if !home.isHittable { app.swipeUp() }
      home.tap()
    }
    for _ in 0..<3 {
      if app.buttons["keyboardSetupSettings"].exists { break }
      tapFooter("上一步", in: app)
    }
    app.buttons["keyboardSetupSettings"].tap()
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 20))
    app.activate()
    XCTAssertTrue(app.buttons["keyboardSetupClose"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["keyboardSetupActivate"].exists)
  }
}
