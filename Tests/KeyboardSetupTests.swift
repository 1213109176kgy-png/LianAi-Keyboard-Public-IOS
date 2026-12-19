import XCTest
import LianAiCore
@testable import LianAiKeyboard

@MainActor
final class KeyboardSetupTests: XCTestCase {
  private func withFixture(_ test: (UserDefaults, KeyboardSetupMailbox) throws -> Void) throws {
    let suite = "keyboard.setup.tests." + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: directory)
    }
    try test(defaults, KeyboardSetupMailbox(directory: directory))
  }

  func testReadingReminderDoesNotGrantPermissionOrCompleteVerification() throws {
    try withFixture { defaults, mailbox in
      let setup = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      XCTAssertFalse(setup.hasReadReminderGuide)
      setup.beginVerification(.fullAccess)
      setup.finishReminderGuide()
      XCTAssertTrue(setup.hasReadReminderGuide)
      XCTAssertFalse(setup.isComplete)
      XCTAssertFalse(setup.hasCompletedBefore)
      XCTAssertTrue(setup.request.isEmpty)
      XCTAssertNil(setup.result)
      XCTAssertTrue(KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox).hasReadReminderGuide)
    }
  }

  func testAdditionRequiresOurExactExtensionIdentifier() async throws {
    let id = try XCTUnwrap(Bundle.main.bundleIdentifier) + ".Keyboard"
    func matches(_ candidate: String) throws -> Bool {
      let data = try NSKeyedArchiver.archivedData(
        withRootObject: ["language": "zh-Hans", "identifier": candidate], requiringSecureCoding: true)
      return KeyboardSetupCoordinator.matchesKeyboard(archive: data)
    }
    XCTAssertTrue(try matches(id))
    XCTAssertTrue(try matches(id + "@sw=default"))
    XCTAssertFalse(KeyboardSetupCoordinator.matchesKeyboard(archive: Data()))
    for other in ["zh-Hans", "zh-Hans-x-lianai", "other." + id, id + "2", id + ".other", id + "-other", id + "_other"] {
      XCTAssertFalse(try matches(other))
    }
  }

  func testSettingsReturnAndStaleReceiptsCannotCompleteSetup() async throws {
    try withFixture { defaults, mailbox in
      let setup = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      setup.willOpenSettings()
      setup.beginVerification(.keyboardSwitch)
      XCTAssertTrue(setup.request.isEmpty)
      XCTAssertFalse(FileManager.default.fileExists(atPath: mailbox.directory.path))
      XCTAssertTrue(setup.didReturnFromSettings())
      XCTAssertFalse(setup.didReturnFromSettings())
      XCTAssertNil(setup.result)
      XCTAssertFalse(setup.isComplete)

      setup.beginVerification(.keyboardSwitch)
      let oldRequest = setup.request
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      setup.willOpenSettings()
      XCTAssertTrue(setup.didReturnFromSettings())
      setup.checkCompletion()
      XCTAssertTrue(setup.request.isEmpty)
      XCTAssertNil(setup.result)
      XCTAssertFalse(setup.hasCompletedBefore)

      setup.beginVerification(.fullAccess)
      XCTAssertNotEqual(setup.request, oldRequest)
      setup.checkCompletion()
      setup.acceptInputProof(KeyboardSetupInputProof.response(oldRequest, fullAccess: true), request: oldRequest)
      XCTAssertNil(setup.result)
      XCTAssertFalse(setup.isComplete)
    }
  }

  func testSettingsRoundTripSurvivesRestartWithoutResumingOldVerification() async throws {
    try withFixture { defaults, mailbox in
      let original = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      original.beginVerification(.keyboardSwitch)
      original.willOpenSettings()
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      let resumed = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      XCTAssertTrue(resumed.waitingForSettings)
      XCTAssertTrue(resumed.didReturnFromSettings())
      XCTAssertFalse(KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox).waitingForSettings)
      resumed.checkCompletion()
      XCTAssertNil(resumed.result)
      XCTAssertFalse(resumed.isComplete)
      resumed.beginVerification(.keyboardSwitch)
      resumed.checkCompletion()
      XCTAssertFalse(resumed.isComplete)
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      resumed.checkCompletion()
      XCTAssertTrue(resumed.isComplete)
    }
  }

  func testPermissionTimeoutRetriesOnlyOnceAndRejectsStaleProofs() async throws {
    try withFixture { defaults, mailbox in
      let setup = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      setup.beginVerification(.fullAccess)
      let original = setup.request
      XCTAssertTrue(setup.retryPermissionCheck(ifPending: original))
      let retry = setup.request
      XCTAssertNotEqual(original, retry)
      XCTAssertFalse(setup.retryPermissionCheck(ifPending: original))
      XCTAssertFalse(setup.retryPermissionCheck(ifPending: retry))
      setup.acceptInputProof(KeyboardSetupInputProof.response(original, fullAccess: true), request: original)
      XCTAssertNil(setup.result)
      setup.acceptInputProof(KeyboardSetupInputProof.response(retry, fullAccess: false), request: retry)
      XCTAssertEqual(setup.result, .accessDenied)
      XCTAssertFalse(setup.retryPermissionCheck(ifPending: retry))
      XCTAssertFalse(setup.hasCompletedBefore)

      setup.beginVerification(.fullAccess)
      XCTAssertTrue(setup.retryPermissionCheck(ifPending: setup.request))
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      setup.checkCompletion()
      XCTAssertEqual(setup.result, .accessGranted)
      XCTAssertFalse(setup.isComplete)
      setup.beginVerification(.keyboardSwitch)
      XCTAssertFalse(setup.retryPermissionCheck(ifPending: setup.request))
      setup.cancelVerification()
      XCTAssertFalse(setup.retryPermissionCheck(ifPending: ""))
      XCTAssertFalse(setup.hasCompletedBefore)
    }
  }

  func testOnlyFreshSwitchReceiptPersistsCompletion() async throws {
    try withFixture { defaults, mailbox in
      let setup = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      setup.beginVerification(.fullAccess)
      try mailbox.confirmFromKeyboard(hasFullAccess: false)
      setup.checkCompletion()
      XCTAssertNil(setup.result)
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      setup.checkCompletion()
      XCTAssertEqual(setup.result, .accessGranted)
      XCTAssertFalse(setup.isComplete)
      XCTAssertFalse(setup.hasCompletedBefore)

      setup.beginVerification(.keyboardSwitch)
      setup.checkCompletion()
      XCTAssertNil(setup.result)
      XCTAssertFalse(setup.isComplete)
      try mailbox.confirmFromKeyboard(hasFullAccess: true)
      setup.checkCompletion()
      XCTAssertEqual(setup.result, .switched)
      XCTAssertTrue(setup.isComplete)
      let relaunched = KeyboardSetupCoordinator(defaults: defaults, mailbox: mailbox)
      XCTAssertTrue(relaunched.isComplete)
      relaunched.restartVerificationIfCompleted()
      relaunched.checkCompletion()
      XCTAssertFalse(relaunched.isComplete)
      XCTAssertTrue(relaunched.hasCompletedBefore)

      // A new installation must not inherit the old shared-container receipt.
      try withFixture { cleanDefaults, _ in
        let reinstalled = KeyboardSetupCoordinator(defaults: cleanDefaults, mailbox: mailbox)
        reinstalled.beginVerification(.keyboardSwitch)
        reinstalled.checkCompletion()
        XCTAssertFalse(reinstalled.isComplete)
      }
    }
  }

  func testMissingSharedContainerRequiresMatchingInputProofForEachCheck() async throws {
    try withFixture { defaults, _ in
      let setup = KeyboardSetupCoordinator(defaults: defaults, mailbox: nil)
      setup.beginVerification(.fullAccess)
      let denied = setup.request
      XCTAssertTrue(KeyboardSetupInputProof.isRequest(denied))
      setup.checkCompletion()
      XCTAssertNil(setup.result)
      XCTAssertFalse(setup.isComplete)
      setup.acceptInputProof(KeyboardSetupInputProof.response(denied, fullAccess: false), request: denied)
      XCTAssertEqual(setup.result, .accessDenied)
      XCTAssertFalse(setup.hasCompletedBefore)

      setup.beginVerification(.fullAccess)
      let allowed = setup.request
      setup.acceptInputProof(KeyboardSetupInputProof.response(denied, fullAccess: true), request: allowed)
      XCTAssertNil(setup.result)
      setup.acceptInputProof(KeyboardSetupInputProof.response(allowed, fullAccess: true), request: allowed)
      XCTAssertEqual(setup.result, .accessGranted)
      XCTAssertFalse(setup.hasCompletedBefore)
      XCTAssertFalse(setup.isComplete)

      setup.beginVerification(.keyboardSwitch)
      let revoked = setup.request
      setup.acceptInputProof(KeyboardSetupInputProof.response(allowed, fullAccess: true), request: allowed)
      XCTAssertNil(setup.result)
      setup.acceptInputProof(KeyboardSetupInputProof.response(revoked, fullAccess: false), request: revoked)
      XCTAssertEqual(setup.result, .accessDenied)
      XCTAssertFalse(setup.isComplete)
      XCTAssertFalse(setup.hasCompletedBefore)

      setup.beginVerification(.keyboardSwitch)
      let current = setup.request
      setup.acceptInputProof(KeyboardSetupInputProof.response(current, fullAccess: true), request: current)
      XCTAssertEqual(setup.result, .switched)
      XCTAssertTrue(setup.hasCompletedBefore)
      XCTAssertTrue(setup.isComplete)
    }
  }
}
