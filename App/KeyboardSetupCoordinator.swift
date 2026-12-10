import Foundation
import LianAiCore
import SwiftUI

@MainActor
final class KeyboardSetupCoordinator: ObservableObject {
  @Published private(set) var isComplete: Bool
  @Published private(set) var error = ""
  @Published private(set) var fullAccessIsMissing = false
  private(set) var verifiedFullAccess = false
  private var verifiesAdditionOnly = false
  private var savesCompletion = true
  var hasCompletedBefore: Bool { defaults.bool(forKey: completedKey) }
  private let defaults: UserDefaults
  private let mailbox: KeyboardSetupMailbox?
  private let challengeKey = "keyboard.setup.challenge.v1"
  private let completedKey = "keyboard.setup.completed.v1"
  private let waitingKey = "keyboard.setup.waitingForSettings.v1"
  private var challenge: UUID?
  private(set) var waitingForSettings = false

  init(defaults: UserDefaults = .standard, mailbox: KeyboardSetupMailbox? = KeyboardSetupChannel.mailbox()) {
    self.defaults = defaults
    self.mailbox = mailbox
    isComplete = defaults.bool(forKey: completedKey)
    challenge = defaults.string(forKey: challengeKey).flatMap(UUID.init(uuidString:))
    waitingForSettings = defaults.bool(forKey: waitingKey)
  }
  func restartVerificationIfCompleted() {
    guard isComplete else { return }
    isComplete = false
    challenge = nil
    error = ""
  }
  func beginVerification(additionOnly: Bool, savesCompletion: Bool) -> String {
    verifiesAdditionOnly = additionOnly
    self.savesCompletion = savesCompletion
    isComplete = false
    let request = UUID()
    fullAccessIsMissing = false
    verifiedFullAccess = false
    challenge = request
    prepare()
    return KeyboardSetupInputProof.request(request)
  }
  func prepare() {
    guard !isComplete else { return }
    if challenge == nil { challenge = UUID() }
    guard let challenge else { return }
    defaults.set(challenge.uuidString, forKey: challengeKey)
    do {
      guard let mailbox else { throw ClientError.message("暂时无法验证，请重新打开 App 后重试") }
      try mailbox.request(challenge)
      error = ""
      checkCompletion()
    } catch { self.error = "共享验证暂时不可用，请切到恋爱键盘后重试。" }
  }
  func checkCompletion() {
    guard !isComplete, let challenge, mailbox?.isConfirmed(challenge) == true else { return }
    complete(fullAccess: true)
  }
  func acceptInputProof(_ text: String, request: String) {
    guard !isComplete, let challenge, request == KeyboardSetupInputProof.request(challenge) else { return }
    if text == KeyboardSetupInputProof.response(request, fullAccess: true) {
      complete(fullAccess: true)
    } else if text == KeyboardSetupInputProof.response(request, fullAccess: false) {
      if verifiesAdditionOnly {
        complete(fullAccess: false)
      } else {
        fullAccessIsMissing = true
        error = "已切换到恋爱键盘，但「允许完全访问」还未开启。"
      }
    }
  }
  private func complete(fullAccess: Bool) {
    verifiedFullAccess = fullAccess
    if savesCompletion { defaults.set(true, forKey: completedKey) }
    isComplete = true
    error = ""
  }
  func willOpenSettings() {
    fullAccessIsMissing = false
    // Recheck the permission after a settings visit; an earlier receipt must not suffice.
    if !isComplete { challenge = UUID(); prepare() }
    waitingForSettings = true
    defaults.set(true, forKey: waitingKey)
  }
  func didReturnFromSettings() -> Bool {
    checkCompletion()
    guard waitingForSettings else { return false }
    waitingForSettings = false
    defaults.removeObject(forKey: waitingKey)
    return true
  }
}
