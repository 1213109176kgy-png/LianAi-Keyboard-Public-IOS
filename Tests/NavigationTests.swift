import XCTest
import LianAiCore
@testable import LianAiKeyboard

@MainActor
final class NavigationTests: XCTestCase {
  func testKeyboardMembershipIsSingleUseAndExpires() async throws {
    let defaults = try XCTUnwrap(UserDefaults(suiteName: Product.group))
    let keys = ["requestedDestination", "keyboardSubscriptionExpiry"]
    let previous = keys.map { defaults.object(forKey: $0) }
    defer { for (key, value) in zip(keys, previous) { defaults.set(value, forKey: key) } }
    let model = AppModel()
    defaults.set("subscription", forKey: keys[0])
    defaults.set(Date().addingTimeInterval(-10), forKey: keys[1])
    model.resumeKeyboardRequest()
    XCTAssertEqual(model.page, .home)
    defaults.set("subscription", forKey: keys[0])
    defaults.set(Date().addingTimeInterval(300), forKey: keys[1])
    model.dialog = .setup
    model.resumeKeyboardRequest()
    XCTAssertEqual(model.page, .subscription)
    XCTAssertNil(model.dialog)
    model.back()
    model.resumeKeyboardRequest()
    XCTAssertEqual(model.page, .profile)
  }
  func testEveryPageUsesAndroidParentInsteadOfVisitHistory() async {
    let expected: [Page: Page] = [
      .home: .home, .profile: .home, .test: .home,
      .subscription: .profile, .settings: .profile, .about: .profile, .guide: .profile,
      .layout: .settings, .effects: .settings, .auxiliary: .settings,
      .management: .settings, .optimize: .settings, .clipboard: .settings,
      .data: .settings, .permissions: .settings,
    ]
    for (page, parent) in expected {
      let model = AppModel()
      model.tab(.test)
      model.navigate(page)
      model.back()
      XCTAssertEqual(model.page, parent, page.rawValue)
    }
  }
  func testModelPageRemembersOnlyItsTwoAndroidEntryPoints() async {
    let model = AppModel()
    model.navigate(.models)
    model.back()
    XCTAssertEqual(model.page, .home)
    model.tab(.settings)
    model.navigate(.models)
    model.navigate(.subscription)
    model.back()
    XCTAssertEqual(model.page, .profile)
    model.tab(.models)
    model.back()
    XCTAssertEqual(model.page, .settings)
  }
}
