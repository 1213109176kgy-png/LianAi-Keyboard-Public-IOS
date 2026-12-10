import LianAiCore
import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @Environment(\.scenePhase) private var phase
  @ObservedObject var setup: KeyboardSetupCoordinator
  @State private var text = ""
  @State private var verificationRequest = ""
  @State private var showAISetup = false
  @State private var issue = ""
  @State private var toast = ""
  @State private var toastID = UUID()
  private var visibleStep: Int { setup.isComplete ? (showAISetup ? 4 : 3) : step }
  @AppStorage("keyboard.setup.guideStep") private var step = 1
  @State private var returnedAfterAdding = false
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
              Text(number < visibleStep ? "✓" : "\(number)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(number <= visibleStep ? Color.white : LA.muted)
                .frame(width: 28, height: 28)
                .background(number <= visibleStep ? LA.accent : LA.key, in: Circle())
                .frame(maxWidth: .infinity)
            }
          }.accessibilityHidden(true)
          if setup.isComplete && !showAISetup {
            Text("恋爱键盘验证成功").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupVerified")
            description("已切换到恋爱键盘，并确认「允许完全访问」已开启。")
            LAButton(title: "继续设置 AI") { showAISetup = true }
              .accessibilityIdentifier("keyboardSetupContinueToAI")
            backLink("关闭", action: dismiss)
          } else if setup.isComplete {
            Text("启用 AI 功能").font(.system(size: 21, weight: .bold))
              .accessibilityIdentifier("keyboardSetupComplete")
            description("恋爱键盘已启用。使用「帮你回」或「超会说」，可订阅会员套餐，也可以配置自己的大模型。")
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
              description("在设置中打开「键盘」，添加「恋爱键盘」，然后回到这里。若此页没有「键盘」，可从「通用 → 键盘 → 键盘」添加。")
              if returnedAfterAdding {
                LAButton(title: "已添加，继续") { step = 2; returnedAfterAdding = false }
                backLink("还没添加，返回设置", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              } else {
                LAButton(title: "去设置", action: openSettings)
                  .accessibilityIdentifier("keyboardSetupSettings")
              }
            } else if !readyToVerify {
              description("在「键盘」中为恋爱键盘打开「允许完全访问」，然后回到这里。在线 AI 需要此权限。")
              LAButton(title: "去开启完全访问", action: openSettings)
                .accessibilityIdentifier("keyboardSetupSettings")
              backLink("验证权限") { readyToVerify = true }
              backLink("上一步") { step = 1 }
            } else {
              description("唤起键盘后，长按地球键选择「恋爱键盘」。如果页面没有自动继续，点键盘上的「验证权限」。")
              TextField("", text: $text)
                .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                .frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true)
              LAButton(title: issue.isEmpty ? "唤起键盘验证" : "重新验证") {
                issue = ""
                setup.prepare()
                verificationRequest = KeyboardSetupInputProof.request(UUID())
                text = verificationRequest
                focused = true
              }
                .accessibilityIdentifier("keyboardSetupActivate")
              backLink("返回检查完全访问") {
                focused = false
                verificationRequest = ""
                issue = ""
                readyToVerify = false
              }
            }
            if !issue.isEmpty {
              Text(issue).font(.system(size: 13, weight: .medium))
                .foregroundStyle(LA.accent)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("keyboardSetupIssue")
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
    }.overlay(alignment: .top) {
      if !toast.isEmpty {
        Text(toast)
          .font(.system(size: 13, weight: .medium))
          .multilineTextAlignment(.center)
          .foregroundStyle(.white)
          .padding(.horizontal, 16).padding(.vertical, 11)
          .background(.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 14))
          .padding(.horizontal, 24).padding(.top, 54)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
          .task(id: toastID) {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            toast = ""
          }
      }
    }.task(id: verificationRequest) {
      guard !verificationRequest.isEmpty else { return }
      do { try await Task.sleep(for: .seconds(8)) } catch { return }
      guard !setup.isComplete, phase == .active, readyToVerify, issue.isEmpty else { return }
      report("还没收到验证结果。请长按地球键，确认已选中「恋爱键盘」，再点键盘上的「验证权限」。")
    }.task {
      if step > 2 { step = 2; readyToVerify = true }
      setup.prepare()
      if phase == .active { refresh() }
      while !Task.isCancelled && !setup.isComplete {
        if phase == .active { setup.checkCompletion() }
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
      }
    }.onChange(of: phase) { _, value in
      if value == .active { refresh() }
      else { focused = false; verificationRequest = "" }
    }.onChange(of: text) { _, value in
      guard focused else { return }
      setup.acceptInputProof(value, request: verificationRequest)
    }.onChange(of: setup.error) { _, error in
      if !error.isEmpty { report(error) }
    }.onChange(of: setup.isComplete) { _, complete in
      if complete {
        focused = false
        verificationRequest = ""
        issue = ""
        toast = ""
      }
    }
  }

  private func refresh() {
    guard setup.didReturnFromSettings(), !setup.isComplete else { return }
    if step == 1 { returnedAfterAdding = true }
    else if step == 2 { readyToVerify = true }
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
        report("无法打开系统设置。请手动打开「设置 → 通用 → 键盘 → 键盘」。")
        return
      }
    }
  }

  private func report(_ message: String) {
    issue = message
    toast = message
    toastID = UUID()
  }

  private func openAIPage(_ page: Page) {
    dismiss()
    model.navigate(page)
  }

  private func dismiss() {
    focused = false
    model.dialog = nil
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
