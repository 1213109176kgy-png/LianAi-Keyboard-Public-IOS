import Foundation
import LianAiCore
import SwiftUI
import UIKit

@MainActor
final class KeyboardSetupCoordinator: ObservableObject {
  // As in RimeRuntime, avoid the synthesized main-actor deinit back-deployment
  // path that crashes in TaskLocal::StopLookupScope on older runtimes.
  deinit {}

  enum Check { case fullAccess, keyboardSwitch }
  enum Result { case accessGranted, accessDenied, switched }

  @Published private(set) var isComplete: Bool
  @Published private(set) var result: Result?
  @Published private(set) var request = ""
  var hasCompletedBefore: Bool { defaults.bool(forKey: completedKey) }
  private let defaults: UserDefaults
  private let mailbox: KeyboardSetupMailbox?
  private let completedKey = "keyboard.setup.completed.v1"
  private let waitingKey = "keyboard.setup.waitingForSettings.v1"
  private var pending: (id: UUID, check: Check, retried: Bool)?
  private(set) var waitingForSettings = false

  init(defaults: UserDefaults = .standard, mailbox: KeyboardSetupMailbox? = KeyboardSetupChannel.mailbox()) {
    self.defaults = defaults
    self.mailbox = mailbox
    waitingForSettings = defaults.bool(forKey: waitingKey)
    isComplete = defaults.bool(forKey: completedKey) && !waitingForSettings
  }

  // The language can be shared by multiple keyboards. Compare our extension's
  // exact ID in the input mode's in-memory archive, without activating any field.
  // UIKit does not promise a fixed archive format. Fail closed if the ID is absent.
  static func matchesKeyboard(archive: Data) -> Bool {
    guard let appID = Bundle.main.bundleIdentifier,
      let plist = try? PropertyListSerialization.propertyList(from: archive, format: nil) as? [String: Any],
      let objects = plist["$objects"] as? [Any] else { return false }
    let id = appID + ".Keyboard"
    return objects.contains { object in
      guard let value = object as? String else { return false }
      return value == id || value.hasPrefix(id + "@")
    }
  }

  static var enabledKeyboard: UITextInputMode? {
    UITextInputMode.activeInputModes.first { mode in
      guard let data = try? NSKeyedArchiver.archivedData(withRootObject: mode, requiringSecureCoding: true)
      else { return false }
      return matchesKeyboard(archive: data)
    }
  }

  // Reading the guide records acknowledgement only, never a permission receipt.
  var hasReadReminderGuide: Bool { defaults.bool(forKey: "keyboard.setup.reminderRead.v1") }

  func finishReminderGuide() {
    cancelVerification()
    defaults.set(true, forKey: "keyboard.setup.reminderRead.v1")
  }

  func restartVerificationIfCompleted() {
    cancelVerification()
    isComplete = false
  }

  func beginVerification(_ check: Check) {
    guard !isComplete, !waitingForSettings else { return }
    issueRequest(check, retried: false)
  }

  // iOS can leave the permission field without a connected extension on a
  // cold launch. Recreate that field once, with a new receipt and input proof.
  func retryPermissionCheck(ifPending original: String) -> Bool {
    guard let pending, case .fullAccess = pending.check, !pending.retried,
      request == original, !waitingForSettings, !isComplete else { return false }
    issueRequest(.fullAccess, retried: true)
    return true
  }

  private func issueRequest(_ check: Check, retried: Bool) {
    let id = UUID()
    result = nil
    pending = (id, check, retried)
    // The dedicated field also works when shared-container writes are unavailable.
    try? mailbox?.request(id)
    request = KeyboardSetupInputProof.request(id)
  }

  func cancelVerification() {
    pending = nil
    request = ""
    result = nil
  }

  func checkCompletion() {
    guard let pending, mailbox?.isConfirmed(pending.id) == true else { return }
    finish(pending.check, fullAccess: true)
  }

  func acceptInputProof(_ text: String, request: String) {
    guard let pending, request == self.request else { return }
    if text == KeyboardSetupInputProof.response(request, fullAccess: true) {
      finish(pending.check, fullAccess: true)
    } else if text == KeyboardSetupInputProof.response(request, fullAccess: false) {
      finish(pending.check, fullAccess: false)
    }
  }

  private func finish(_ check: Check, fullAccess: Bool) {
    pending = nil
    request = ""
    if !fullAccess {
      result = .accessDenied
    } else if check == .fullAccess {
      result = .accessGranted
    } else {
      defaults.set(true, forKey: completedKey)
      isComplete = true
      result = .switched
    }
  }

  func willOpenSettings() {
    // Visiting Settings must never register a challenge or advance a step.
    cancelVerification()
    waitingForSettings = true
    defaults.set(true, forKey: waitingKey)
  }

  func didReturnFromSettings() -> Bool {
    guard waitingForSettings else { return false }
    waitingForSettings = false
    defaults.removeObject(forKey: waitingKey)
    return true
  }
}
