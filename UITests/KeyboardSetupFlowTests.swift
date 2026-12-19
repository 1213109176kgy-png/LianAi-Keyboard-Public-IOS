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
    attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
  }
  private func verifySettingsOpened(_ settings: XCUIApplication, line: UInt = #line) {
    let start = ProcessInfo.processInfo.systemUptime
    let opened = settings.wait(for: .runningForeground, timeout: 20)
    print("SETTINGS_FOREGROUND wait_seconds=\(ProcessInfo.processInfo.systemUptime - start) opened=\(opened)")
    if !opened {
      let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      screen.name = "未能进入系统设置"
      screen.lifetime = .keepAlways
      add(screen)
    }
    XCTAssertTrue(opened, "系统设置未成为前台应用", line: line)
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
    if destination.exists { return }
    next.press(forDuration: 1)
    let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘")).firstMatch
    XCTAssertTrue(choice.waitForExistence(timeout: 3), app.debugDescription)
    choice.tap()
  }
  private func verifyButton(_ app: XCUIApplication, on step: String) -> XCUIElement {
    let status = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
      "keyboardSetupStatus", step)).firstMatch
    XCTAssertTrue(status.waitForExistence(timeout: 10), app.debugDescription)
    let verify = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
      "keyboardSetupActivate", "验证")).firstMatch
    XCTAssertTrue(verify.waitForExistence(timeout: 5), app.debugDescription)
    XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 0.5), "还没到切换键盘这一步")
    return verify
  }
  private func assertIssue(_ message: String, above button: XCUIElement, in app: XCUIApplication) {
    let error = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
      "keyboardSetupIssue", message)).firstMatch
    XCTAssertTrue(error.waitForExistence(timeout: 12), app.debugDescription)
    XCTAssertTrue(button.waitForExistence(timeout: 5), app.debugDescription)
    XCTAssertLessThanOrEqual(error.frame.maxY, button.frame.minY)
    XCTAssertTrue(button.isHittable)
  }
  func testAddKeyboardEntryOpensSettingsAndRemainsAvailableAfterReturn() {
    let app = XCUIApplication()
    app.launch()
    let add = app.buttons["keyboardSetupSettings"]
    XCTAssertTrue(add.waitForExistence(timeout: 12))
    XCTAssertEqual(add.label, "去添加恋爱键盘")
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    add.tap()
    verifySettingsOpened(settings)
    app.activate()
    _ = verifyButton(app, on: "添加恋爱键盘")
    XCTAssertTrue(add.exists)
    app.buttons["keyboardSetupClose"].tap()

    let homeAdd = app.buttons["homeAddKeyboard"]
    if !homeAdd.isHittable { app.swipeUp() }
    homeAdd.tap()
    verifySettingsOpened(settings)
    app.activate()
    _ = verifyButton(app, on: "添加恋爱键盘")
    XCTAssertTrue(add.exists)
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
    verifySettingsOpened(settings)
    app.activate()
    let verifyAddition = verifyButton(app, on: "添加恋爱键盘")
    verifyAddition.tap()
    assertIssue("还没检测到「恋爱键盘」。请在系统设置中添加后再验证。", above: verifyAddition, in: app)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "添加恋爱键盘")
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    XCTAssertFalse(app.staticTexts["keyboardSetupComplete"].exists)
    capture("返回未启用-保持未完成", app)
    app.buttons["keyboardSetupSettings"].tap()
    verifySettingsOpened(settings)
    let access = KeyboardTestSettings.accessSwitch(settings)
    XCTAssertEqual(access.value as? String, "0", "全新模拟器应尚未授予完全访问")
    capture("系统设置-已添加且未开完全访问", settings)
    app.activate()
    verifyButton(app, on: "添加恋爱键盘").tap()
    let verifyAccess = verifyButton(app, on: "允许完全访问")
    XCTAssertEqual(app.buttons["keyboardSetupSettings"].label, "前往系统设置")
    capture("已添加-无需切换键盘", app)
    verifyAccess.tap()
    let welcome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
    if welcome.waitForExistence(timeout: 2) { welcome.tap() }
    assertIssue("「允许完全访问」还未开启。请在系统设置中打开后再验证。", above: verifyAccess, in: app)
    XCTAssertEqual(app.staticTexts["keyboardSetupStatus"].label, "允许完全访问")
    app.buttons["keyboardSetupSettings"].tap()
    verifySettingsOpened(settings)
    let permission = KeyboardTestSettings.accessSwitch(settings)
    KeyboardTestSettings.grantAccess(permission, in: settings)
    // Relaunch also verifies recovery if the containing app was terminated while
    // Settings changed the keyboard's access. Do not depend on a suspended process.
    app.launch()
    verifyButton(app, on: "允许完全访问").tap()
    let switchStep = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@",
      "keyboardSetupStatus", "切换到恋爱键盘")).firstMatch
    XCTAssertTrue(switchStep.waitForExistence(timeout: 10), app.debugDescription)
    XCTAssertFalse(app.buttons["keyboardSetupContinueToAI"].exists, "权限验证不能代替切换检查")
    XCTAssertFalse(app.staticTexts["keyboardSetupComplete"].exists)
    capture("第三步-尚未验证切换", app)
    app.buttons["keyboardSetupActivate"].tap()
    chooseKeyboard(app, until: app.buttons["keyboardSetupContinueToAI"])
    XCTAssertTrue(app.buttons["keyboardSetupContinueToAI"].waitForExistence(timeout: 10))
    app.buttons["keyboardSetupContinueToAI"].tap()
    XCTAssertTrue(app.staticTexts["keyboardSetupComplete"].waitForExistence(timeout: 10), app.debugDescription)
    XCTAssertTrue(app.buttons["keyboardSetupSubscription"].exists)
    XCTAssertTrue(app.buttons["keyboardSetupModels"].exists)
    capture("第四步-AI开通入口", app)
    for (entry, title) in [("keyboardSetupModels", "大模型配置"), ("keyboardSetupSubscription", "订阅套餐")] {
      app.buttons[entry].tap()
      XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 6), app.debugDescription)
      app.buttons["返回"].tap()
      XCTAssertTrue(app.buttons["keyboardSetupFinish"].waitForExistence(timeout: 6))
      XCTAssertTrue(app.buttons["keyboardSetupModels"].exists && app.buttons["keyboardSetupSubscription"].exists,
                    "未配置时应返回第四步，不能仅凭访问页面显示已就绪")
    }
    app.buttons["keyboardSetupFinish"].tap()
    app.terminate(); app.launch()
    XCTAssertTrue(app.buttons["我的"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["keyboardSetupSettings"].waitForExistence(timeout: 3))
    capture("再次打开-不重复提示", app)
  }
}
