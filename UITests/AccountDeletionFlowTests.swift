import XCTest

/// Creates and deletes only a disposable account. No existing review account is used.
@MainActor final class AccountDeletionFlowTests: XCTestCase {
  nonisolated override func setUpWithError() throws { continueAfterFailure = false }
  func testRegistrationCancellationWrongPasswordAndPermanentDeletion() throws {
    let app = XCUIApplication()
    app.launchEnvironment["LIANAI_PREVIEW_PAGE"] = "profile"
    app.launch()
    let login = app.buttons.containing(.staticText, identifier: "未登录").firstMatch
    XCTAssertTrue(login.waitForExistence(timeout: 10))
    login.tap()
    app.buttons["还没有账号？免费注册"].tap()
    let phone = "199" + String(format: "%08d", Int.random(in: 0...99_999_999))
    let password = "UITest-" + UUID().uuidString
    let phoneField = app.textFields["手机号"]
    phoneField.tap(); phoneField.typeText(phone)
    let secret = app.secureTextFields["密码（8~64 位）"]
    secret.tap(); secret.typeText(password)
    app.buttons["注册并登录"].tap()
    let entry = app.buttons["deleteAccountEntry"]
    XCTAssertTrue(entry.waitForExistence(timeout: 30), "Disposable registration must succeed")
    entry.tap()
    XCTAssertTrue(app.staticTexts["永久删除，无法恢复"].exists)
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "模拟器-注销账号说明"; shot.lifetime = .keepAlways; add(shot)
    app.buttons["取消"].tap()
    XCTAssertTrue(entry.waitForExistence(timeout: 3))
    entry.tap()
    let field = app.secureTextFields["deleteAccountPassword"]
    field.tap(); field.typeText("incorrect-password")
    app.buttons["deleteAccountSubmit"].tap()
    app.alerts.buttons["取消"].tap()
    XCTAssertTrue(field.exists, "Cancelling final confirmation must retain the account")
    app.buttons["deleteAccountSubmit"].tap()
    app.alerts.buttons["永久注销"].tap()
    XCTAssertTrue(app.staticTexts["账号密码不正确"].waitForExistence(timeout: 30))
    field.tap()
    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "incorrect-password".count))
    field.typeText(password)
    app.buttons["deleteAccountSubmit"].tap()
    app.alerts.buttons["永久注销"].tap()
    XCTAssertTrue(login.waitForExistence(timeout: 30), "Account must return to logged-out state")
    XCTAssertFalse(entry.exists)
    app.terminate(); app.launch()
    XCTAssertTrue(login.waitForExistence(timeout: 10), "Deleted login must not return after relaunch")
  }
}
