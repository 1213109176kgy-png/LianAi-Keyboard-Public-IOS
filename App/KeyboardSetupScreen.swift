import LianAiCore
import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: SharedStore
  @Environment(\.scenePhase) private var phase
  @ObservedObject var setup: KeyboardSetupCoordinator
  @State private var text = ""
  @State private var verificationRequest = ""
  @State private var showAISetup = false
  @State private var checkingAI = false
  @State private var officialAIReady = false
  @State private var aiCheckFailed = false
  @State private var customAIReady = false
  @State private var aiFailureReason = ""
  private var aiReady: Bool { customAIReady || officialAIReady }
  @State private var issue = ""
  private var visibleStep: Int { setup.isComplete && (step == 3 || recheckingExistingSetup) ? (aiReady || showAISetup ? 4 : 3) : step }
  @AppStorage("keyboard.setup.guideStep") private var step = 1
  @State private var recheckingExistingSetup = false
  @State private var readyToVerify = false
  @FocusState private var focused: Bool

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
          if setup.isComplete && (step == 3 || recheckingExistingSetup) && aiReady {
            Text("恭喜，恋爱键盘可以正常使用了").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupComplete")
            description("已验证键盘和完全访问，AI 功能也已配置。")
            LAButton(title: "关闭", action: dismiss)
              .accessibilityIdentifier("keyboardSetupFinish")
          } else if setup.isComplete && (step == 3 || recheckingExistingSetup) && checkingAI {
            ProgressView("正在检查 AI 配置…")
          } else if setup.isComplete && (step == 3 || recheckingExistingSetup) && !showAISetup {
            Text("恋爱键盘验证成功").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupVerified")
            description("已切换到恋爱键盘，并确认「允许完全访问」已开启。")
            LAButton(title: "继续设置 AI") { showAISetup = true }
              .accessibilityIdentifier("keyboardSetupContinueToAI")
            backLink("关闭", action: dismiss)
          } else if setup.isComplete && (step == 3 || recheckingExistingSetup) {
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
              description("点下方按钮打开系统设置，进入「键盘」，打开「恋爱键盘」开关。")
              description("如果没有「键盘」选项，请到「设置 → 通用 → 键盘 → 键盘 → 添加新键盘」，选择「恋爱键盘」。")
              if !issue.isEmpty { verificationDescription(issue) }
              if readyToVerify {
                LAButton(title: "已添加，去验证") { advanceSettingsStep(to: 2) }
                  .accessibilityIdentifier("keyboardSetupActivate")
                backLink("重新打开系统设置", action: openSettings)
              } else {
                LAButton(title: "去添加恋爱键盘", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
                backLink("已添加，去验证") { advanceSettingsStep(to: 2) }
                  .accessibilityIdentifier("keyboardSetupActivate")
              }
            } else if step == 2 {
              verificationDescription("为恋爱键盘打开「允许完全访问」，回到此页后进入下一步验证。")
              if readyToVerify {
                LAButton(title: "已开启，去验证") { advanceSettingsStep(to: 3) }
                  .accessibilityIdentifier("keyboardSetupActivate")
                backLink("返回系统设置", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              } else {
                LAButton(title: "去开启完全访问", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
                backLink("已开启，去验证") { advanceSettingsStep(to: 3) }
                  .accessibilityIdentifier("keyboardSetupActivate")
              }
              backLink("上一步") { advanceSettingsStep(to: 1) }
            } else {
              verificationDescription("长按地球键选择「恋爱键盘」，切换后会自动验证。")
              verificationField
              if setup.fullAccessIsMissing {
                LAButton(title: "前往设置开启权限", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              } else {
                LAButton(title: issue.isEmpty ? (step == 2 ? "验证权限" : "验证键盘切换") : "重新验证", action: beginVerification)
                  .accessibilityIdentifier("keyboardSetupActivate")
                if !issue.isEmpty && step < 3 {
                  backLink("返回系统设置", action: openSettings)
                    .accessibilityIdentifier("keyboardSetupSettings")
                }
              }
              if step > 1 && !setup.fullAccessIsMissing {
                backLink("返回检查完全访问") {
                  focused = false
                  verificationRequest = ""
                  issue = ""
                  readyToVerify = false
                  step = 2
                }
              }
              if step > 1 { backLink("找不到恋爱键盘？返回添加") {
                focused = false
                verificationRequest = ""
                issue = ""
                readyToVerify = false
                step = 1
                recheckingExistingSetup = false
              } }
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
    }.task(id: verificationRequest) {
      guard !verificationRequest.isEmpty else { return }
      do { try await Task.sleep(for: .seconds(8)) } catch { return }
      guard !setup.isComplete, phase == .active, readyToVerify, issue.isEmpty else { return }
      report("还没收到验证结果。请长按地球键，确认已选中「恋爱键盘」，再回到此页验证。")
    }.task {
      if model.openAdditionSettingsOnPresentation {
        model.openAdditionSettingsOnPresentation = false
        step = 1
        openSettings()
      } else if model.returnedFromKeyboardAISetup {
        model.returnedFromKeyboardAISetup = false
        step = 3
        showAISetup = true
      } else {
        if setup.hasCompletedBefore {
          recheckingExistingSetup = true
          step = 2
          readyToVerify = true
        } else if step == 3 {
          readyToVerify = true
        }
        let returnedFromSettings = refresh()
        if recheckingExistingSetup && !returnedFromSettings && !setup.isComplete {
          await Task.yield()
          beginVerification()
        }
      }

      while !Task.isCancelled {
        if phase == .active, !verificationRequest.isEmpty { setup.checkCompletion() }
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
      }
    }.task(id: setup.isComplete && (step == 3 || recheckingExistingSetup)) {
      if setup.isComplete && (step == 3 || recheckingExistingSetup) { await refreshAI() }
    }.onChange(of: phase) { _, value in
      if value == .active { _ = refresh() }
      else { focused = false; verificationRequest = "" }
    }.onChange(of: text) { _, value in
      guard focused else { return }
      setup.acceptInputProof(value, request: verificationRequest)
    }.onChange(of: setup.fullAccessIsMissing) { _, missing in
      if missing {
        focused = false
        verificationRequest = ""
        step = 2
        readyToVerify = false
      }
    }.onChange(of: setup.error) { _, error in
      if !error.isEmpty { report(error) }
    }.onChange(of: setup.isComplete) { _, complete in
      if complete {
        focused = false
        verificationRequest = ""
        issue = ""
        if step < 3 && !recheckingExistingSetup {
          step = step == 1 && !setup.verifiedFullAccess ? 2 : 3
          readyToVerify = step == 3
          setup.restartVerificationIfCompleted()
        }
      }
    }
  }

  private var verificationField: some View {
    TextField("", text: $text)
      .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
      .frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true)
  }

  private func advanceSettingsStep(to nextStep: Int) {
    focused = false
    verificationRequest = ""
    issue = ""
    readyToVerify = false
    step = nextStep
    if nextStep == 3 {
      setup.restartVerificationIfCompleted()
    }
  }

  private func beginVerification() {
    guard !setup.isComplete else { return }
    readyToVerify = true
    issue = ""
    verificationRequest = setup.beginVerification(additionOnly: false, savesCompletion: step == 3 || recheckingExistingSetup)
    text = verificationRequest
    focused = true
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
  private func refresh() -> Bool {
    guard setup.didReturnFromSettings(), !setup.isComplete else { return false }
    readyToVerify = true
    return true
  }

  private func openSettings() {
    focused = false
    verificationRequest = ""
    issue = ""
    setup.willOpenSettings()
    Task {
      guard let url = URL(string: UIApplication.openSettingsURLString),
        await UIApplication.shared.open(url) else {
        _ = setup.didReturnFromSettings()
        report("无法打开系统设置。请手动打开「设置 → 通用 → 键盘 → 键盘」，选择「恋爱键盘」。")
        return
      }
    }
  }

  private func report(_ message: String) {
    issue = message
  }

  private func openAIPage(_ page: Page) {
    dismiss()
    model.openKeyboardAISetupPage(page)
  }

  private func dismiss() {
    focused = false
    model.dialog = nil
  }

  private func verificationDescription(_ text: String) -> some View {
    let failure = issue.isEmpty ? (aiCheckFailed ? aiFailureReason : "") : issue
    return Text(failure.isEmpty ? text : failure)
      .font(.system(size: 14, weight: failure.isEmpty ? .regular : .medium))
      .foregroundStyle(failure.isEmpty ? LA.muted : LA.accent)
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
