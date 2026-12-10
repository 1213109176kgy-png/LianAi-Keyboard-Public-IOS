import XCTest
@testable import LianAiCore

@MainActor final class AccountDeletionTests: XCTestCase {
  func testAuthenticatedDeletionRequiresExplicitSuccessAndPreservesPasswordWhitespace() async throws {
    let transport = FixtureTransport(#"{"ok":true,"deleted":true}"#)
    try await APIClient(transport: transport).deleteAccount(token: "test-session", password: " pass word ")
    let request = await transport.last()
    XCTAssertEqual(request?.url?.path, "/api/app/auth/delete-account")
    XCTAssertEqual(request?.httpMethod, "POST")
    XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer test-session")
    let body = try JSONSerialization.jsonObject(with: XCTUnwrap(request?.httpBody)) as? [String: String]
    XCTAssertEqual(body, ["password": " pass word ", "confirmation": "DELETE"])
    for (status, response) in [(200, #"{"ok":true,"deleted":false}"#), (401, #"{"message":"请先登录"}"#), (503, #"{"message":"账号暂未注销"}"#)] {
      do {
        try await APIClient(transport: FixtureTransport(response, status: status))
          .deleteAccount(token: "test-session", password: "test-password")
        XCTFail("Deletion must not succeed without server confirmation")
      } catch {}
    }
  }
  func testInvalidDeletionInputDoesNotReachServer() async throws {
    let transport = FixtureTransport(#"{"ok":true,"deleted":true}"#)
    for (token, password) in [("", "password"), ("session", ""), ("session", String(repeating: "😀", count: 33))] {
      do {
        try await APIClient(transport: transport).deleteAccount(token: token, password: password)
        XCTFail("Expected validation error")
      } catch {}
    }
    let request = await transport.last()
    XCTAssertNil(request)
  }
  func testDeletedIdentityIsUnusableEvenWhenKeychainCleanupFails() throws {
    let suite = "deletion.tests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let vault = DeletionVault()
    let store = SharedStore(defaults: defaults, vault: vault)
    try store.saveSession(Session(token: "deleted-session", user: User(id: "deleted-user")))
    store.settings.history = [HistoryEntry(kind: "reply", content: "private")]
    store.settings.clipboard = [Word(term: "private")]
    vault.fail = true
    XCTAssertThrowsError(try store.forgetDeletedAccount())
    XCTAssertNil(store.user)
    XCTAssertNil(store.token())
    XCTAssertTrue(store.settings.history.isEmpty)
    XCTAssertTrue(store.settings.clipboard.isEmpty)
    let relaunched = SharedStore(defaults: defaults, vault: vault)
    XCTAssertNil(relaunched.user)
    XCTAssertNil(relaunched.token())
    XCTAssertTrue(relaunched.settings.history.isEmpty)
  }
}
@MainActor private final class DeletionVault: CredentialVault {
  var value: String?
  var fail = false
  func read(key: String) -> String? { value }
  func write(_ value: String, key: String) throws {
    if fail { throw ClientError.message("fixture Keychain failure") }
    self.value = value.isEmpty ? nil : value
  }
}
