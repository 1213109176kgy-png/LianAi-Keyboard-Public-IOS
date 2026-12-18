import Foundation
import LianAiCore
import SwiftUI
import UIKit

@MainActor
final class KeyboardSetupCoordinator: ObservableObject {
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
  private var pending: (id: UUID, check: Check)?
  private(set) var waitingForSettings = false

  init(defaults: UserDefaults = .standard, mailbox: KeyboardSetupMailbox? = KeyboardSetupChannel.mailbox()) {
    self.defaults = defaults
    self.mailbox = mailbox
    waitingForSettings = defaults.bool(forKey: waitingKey)
    isComplete = defaults.bool(forKey: completedKey) && !waitingForSettings
  }

  // Match our private-use BCP 47 tag, never just "zh-Hans" or the number of keyboards.
  // Older installations may still have the previous language cached by iOS.
  static func matchesKeyboard(language: String?, modeDescription: @autoclosure () -> String) -> Bool {
    if language?.replacingOccurrences(of: "_", with: "-").lowercased() == "zh-hans-x-lianai" { return true }
    guard let appID = Bundle.main.bundleIdentifier else { return false }
    let id = appID + ".Keyboard"
    return modeDescription().split { !$0.isLetter && !$0.isNumber && !".-_".contains($0) }
      .contains { $0 == id }
  }

  static var enabledKeyboard: UITextInputMode? {
    UITextInputMode.activeInputModes.first {
      matchesKeyboard(language: $0.primaryLanguage, modeDescription: $0.description)
    }
  }

  func restartVerificationIfCompleted() {
    cancelVerification()
    isComplete = false
  }

  func beginVerification(_ check: Check) {
    guard !isComplete, !waitingForSettings else { return }
    let id = UUID()
    result = nil
    pending = (id, check)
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
