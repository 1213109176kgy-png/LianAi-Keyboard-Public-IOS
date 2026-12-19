import LianAiCore
import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: SharedStore
  @Environment(\.scenePhase) private var phase
  @ObservedObject var setup: KeyboardSetupCoordinator
  @State private var permissionMode: UITextInputMode?
  @State private var showAISetup = false
  @State private var checkingAI = false
  @State private var officialAIReady = false
  @State private var aiCheckFailed = false
  @State private var customAIReady = false
  @State private var aiFailureReason = ""
  private var aiReady: Bool { customAIReady || officialAIReady }
  @State private var issue = ""
  private var visibleStep: Int { setup.isComplete ? (aiReady || showAISetup ? 4 : 3) : step }
  @AppStorage("keyboard.setup.guideStep") private var step = 1
  @State private var recheckingExistingSetup = false
  @State private var readyToVerify = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          ProgressView(value: Double(visibleStep), total: 4)
            .tint(LA.accent)
            .accessibilityLabel("启用进度")
          HStack {
            ForEach(1...4, id: \.self) { number in
              Text(number < visibleStep || (setup.isComplete && aiReady) ? "✓" : "\(number)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(number <= visibleStep ? Color.white : LA.muted)
                .frame(width: 28, height: 28)
                .background(number <= visibleStep ? LA.accent : LA.key, in: Circle())
                .frame(maxWidth: .infinity)
            }
          }.accessibilityHidden(true)
          if setup.isComplete && aiReady {
            Text("恭喜，恋爱键盘可以正常使用了").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupComplete")
            description("已验证键盘和完全访问，AI 功能也已配置。")
            LAButton(title: "关闭", action: dismiss)
              .accessibilityIdentifier("keyboardSetupFinish")
          } else if setup.isComplete && checkingAI {
            ProgressView("正在检查 AI 配置…")
          } else if setup.isComplete && !showAISetup {
            Text("恋爱键盘验证成功").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupVerified")
            description("已切换到恋爱键盘，并确认「允许完全访问」已开启。")
            LAButton(title: "继续设置 AI") { showAISetup = true }
              .accessibilityIdentifier("keyboardSetupContinueToAI")
            backLink("关闭", action: dismiss)
          } else if setup.isComplete {
            Text("启用 AI 功能").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupComplete")
            verificationDescription(aiCheckFailed ? aiFailureReason : "恋爱键盘已启用。使用「帮你回」或「超会说」，可订阅会员套餐，也可以配置自己的大模型。")
            if aiCheckFailed {
              LAButton(title: "重新检查 AI") { Task { await refreshAI() } }
            }
            LAButton(title: "查看订阅套餐") { openAIPage(.subscription) }
              .accessibilityIdentifier("keyboardSetupSubscription")
            LAButton(title: "配置大模型", filled: false) { openAIPage(.models) }
              .accessibilityIdentifier("keyboardSetupModels")
            Button("关闭", action: dismiss)
              .font(.system(size: 13)).foregroundStyle(LA.muted)
              .frame(maxWidth: .infinity)
              .accessibilityIdentifier("keyboardSetupFinish")
          } else {
            Text(step == 1 ? "添加恋爱键盘" : step == 2 ? "允许完全访问" : "切换到恋爱键盘")
              .font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupStatus")
            if step == 1 {
              if readyToVerify {
                verificationDescription("点「验证」检查是否已添加恋爱键盘。")
                LAButton(title: "验证", action: verifyAddition)
                  .accessibilityIdentifier("keyboardSetupActivate")
                backLink("重新打开系统设置", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              } else {
                description("打开系统设置，进入「键盘」，打开「恋爱键盘」开关。")
                description("如果没有「键盘」选项，请到「设置 → 通用 → 键盘 → 键盘 → 添加新键盘」，选择「恋爱键盘」。")
                LAButton(title: "去添加恋爱键盘", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              }
            } else if step == 2 {
              verificationDescription("如果已开启「允许完全访问」，直接点「验证」。还没开启的话，请先到系统设置中打开。")
              LAButton(title: setup.request.isEmpty ? "验证" : "正在验证完全访问…", action: verifyAccess)
                .disabled(!setup.request.isEmpty)
                .accessibilityIdentifier("keyboardSetupActivate")
              backLink("前往系统设置", action: openSettings)
                .accessibilityIdentifier("keyboardSetupSettings")
              backLink("上一步") { goToStep(1) }
            } else {
              verificationDescription("点「验证键盘切换」，长按地球键选择「恋爱键盘」。已经选中的话会自动通过。")
              LAButton(title: issue.isEmpty ? "验证键盘切换" : "重新验证", action: verifySwitch)
                .accessibilityIdentifier("keyboardSetupActivate")
              backLink("返回检查完全访问") { goToStep(2) }
              backLink("找不到恋爱键盘？返回添加") { goToStep(1) }
            }
          }
        }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
      }.background(LA.background).foregroundStyle(LA.ink)
        .navigationTitle("启用恋爱键盘").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          if !setup.isComplete {
            ToolbarItem(placement: .topBarTrailing) {
              Button("稍后设置", action: dismiss).accessibilityIdentifier("keyboardSetupClose")
            }
          }
        }
    }.background {
      if step >= 2, !setup.request.isEmpty {
        VerificationField(request: setup.request, mode: step == 2 ? permissionMode : nil) { text, request in
          setup.acceptInputProof(text, request: request)
        }
        .id(setup.request)
        .frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true)
      }
    }.task(id: setup.request) {
      let request = setup.request
      guard !request.isEmpty else { return }
      for _ in 0..<24 {
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
        guard phase == .active, setup.request == request else { return }
        setup.checkCompletion()
      }
      guard setup.request == request else { return }
      if step == 2 {
        if setup.retryPermissionCheck(ifPending: request) { return }
        setup.cancelVerification()
        issue = "暂时无法验证完全访问。请检查系统设置后再验证。"
      } else {
        // Keep the keyboard visible for people who need longer to find the globe.
        issue = "还没检测到切换。请长按地球键选择「恋爱键盘」。"
      }
    }.task {
      if model.openAdditionSettingsOnPresentation {
        model.openAdditionSettingsOnPresentation = false
        goToStep(1)
        openSettings()
      } else if model.returnedFromKeyboardAISetup {
        model.returnedFromKeyboardAISetup = false
        step = 3
        showAISetup = true
      } else if setup.waitingForSettings {
        if phase == .active { refresh() }
      } else if model.openAccessCheckOnPresentation {
        model.openAccessCheckOnPresentation = false
        goToStep(step == 1 && !setup.hasCompletedBefore ? 1 : 2)
      } else if setup.hasCompletedBefore {
        recheckingExistingSetup = true
        step = 3
        verifySwitch()
      } else if step == 1 {
        readyToVerify = KeyboardSetupCoordinator.enabledKeyboard != nil
      }
    }.task(id: setup.isComplete) {
      if setup.isComplete { await refreshAI() }
    }.onChange(of: phase) { _, value in
      if value == .active { refresh() }
      else { setup.cancelVerification() }
    }.onDisappear {
      setup.cancelVerification()
    }.onChange(of: setup.result) { _, result in
      switch result {
      case .accessDenied:
        goToStep(2)
        issue = "「允许完全访问」还未开启。请在系统设置中打开后再验证。"
      case .accessGranted:
        goToStep(3)
      case .switched:
        issue = ""
      case nil:
        break
      }
    }
  }

  private func goToStep(_ next: Int) {
    setup.cancelVerification()
    permissionMode = nil
    recheckingExistingSetup = false
    issue = ""
    readyToVerify = true
    step = next
  }

  private func verifyAddition() {
    guard KeyboardSetupCoordinator.enabledKeyboard != nil else {
      issue = "还没检测到「恋爱键盘」。请在系统设置中添加后再验证。"
      return
    }
    goToStep(2)
  }

  private func verifyAccess() {
    guard let mode = KeyboardSetupCoordinator.enabledKeyboard else {
      goToStep(1)
      issue = "还没检测到「恋爱键盘」。请在系统设置中添加后再验证。"
      return
    }
    issue = ""
    permissionMode = mode
    setup.beginVerification(.fullAccess)
  }

  private func verifySwitch() {
    issue = ""
    permissionMode = nil
    setup.beginVerification(.keyboardSwitch)
  }

  private func refreshAI() async {
    guard !checkingAI else { return }
    checkingAI = true
    aiCheckFailed = false
    aiFailureReason = ""
    officialAIReady = false
    customAIReady = false
    defer { checkingAI = false }

    if let endpoint = store.settings.endpoint, endpoint.isConfigured,
      let key = SecretStore.read(key: "modelKey"), !key.isEmpty {
      do {
        try await APIClient.shared.test(endpoint: endpoint, key: key)
        guard !Task.isCancelled else { return }
        customAIReady = true
        return
      } catch {
        guard !Task.isCancelled else { return }
        aiFailureReason = "自定义大模型连接失败。请检查接口地址、模型名称和 API Key 后重试。"
      }
    }
    if let token = store.token() {
      do {
        let config = try await APIClient.shared.config(token: token)
        guard !Task.isCancelled, store.token() == token else { return }
        officialAIReady = config.user?.vip?.isActive == true
          && config.features.replySuggestions.enabled && config.features.superSpeak.enabled
        if !officialAIReady && config.user?.vip?.isActive == true && aiFailureReason.isEmpty {
          aiFailureReason = "会员已开通，但官方 AI 暂未就绪。请重试或配置自己的大模型。"
        }
      } catch {
        guard !Task.isCancelled else { return }
        if aiFailureReason.isEmpty { aiFailureReason = "暂时无法检查会员 AI 状态，请检查网络后重试。" }
      }
    }
    aiCheckFailed = !aiReady && !aiFailureReason.isEmpty
    if recheckingExistingSetup && !aiReady { showAISetup = true }
  }
  private func refresh() {
    guard setup.didReturnFromSettings() else { return }
    readyToVerify = true
  }

  private func openSettings() {
    permissionMode = nil
    issue = ""
    setup.willOpenSettings()
    Task {
      guard let url = URL(string: UIApplication.openSettingsURLString),
        await UIApplication.shared.open(url) else {
        _ = setup.didReturnFromSettings()
        readyToVerify = true
        issue = "无法打开系统设置。请手动打开「设置 → 通用 → 键盘 → 键盘」，选择「恋爱键盘」。"
        return
      }
    }
  }

  private func openAIPage(_ page: Page) {
    dismiss()
    model.openKeyboardAISetupPage(page)
  }

  private func dismiss() {
    setup.cancelVerification()
    model.dialog = nil
  }

  private func verificationDescription(_ text: String) -> some View {
    let failure = issue.isEmpty ? (aiCheckFailed ? aiFailureReason : "") : issue
    return Text(failure.isEmpty ? text : failure)
      .font(.system(size: 14, weight: failure.isEmpty ? .regular : .medium))
      .foregroundStyle(failure.isEmpty ? LA.muted : Color.red)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("keyboardSetupIssue")
  }

  private func description(_ text: String) -> some View {
    Text(text).font(.system(size: 14)).foregroundStyle(LA.muted)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func backLink(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 14, weight: .semibold))
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }.buttonStyle(.plain).foregroundStyle(LA.accent)
  }
}

// Only the permission check requests a particular input mode. The switch check
// uses an ordinary responder so it observes the keyboard the user selects.
private struct VerificationField: UIViewRepresentable {
  let request: String
  let mode: UITextInputMode?
  let onChange: (String, String) -> Void

  final class Field: UITextField {
    var preferredMode: UITextInputMode?
    override var textInputContextIdentifier: String? {
      preferredMode == nil ? super.textInputContextIdentifier : "keyboard.setup.permission"
    }
    override var textInputMode: UITextInputMode? { preferredMode ?? super.textInputMode }
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard window != nil else { return }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.window != nil else { return }
        self.becomeFirstResponder()
      }
    }
  }

  func makeUIView(context: Context) -> Field {
    let field = Field()
    field.preferredMode = mode
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.text = request
    field.addAction(UIAction { [weak field] _ in
      onChange(field?.text ?? "", request)
    }, for: .editingChanged)
    return field
  }

  func updateUIView(_ uiView: Field, context: Context) {}

  static func dismantleUIView(_ uiView: Field, coordinator: ()) {
    uiView.resignFirstResponder()
    if uiView.preferredMode != nil {
      UIResponder.clearTextInputContextIdentifier("keyboard.setup.permission")
    }
  }
}
