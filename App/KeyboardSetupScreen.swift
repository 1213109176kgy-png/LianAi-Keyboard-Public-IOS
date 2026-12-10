import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @Environment(\.scenePhase) private var phase
  @ObservedObject var setup: KeyboardSetupCoordinator
  @State private var text = ""
  @AppStorage("keyboard.setup.guideStep") private var step = 1
  @State private var returnedAfterAdding = false
  @State private var readyToVerify = false
  @FocusState private var focused: Bool

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          ProgressView(value: Double(setup.isComplete ? 4 : step), total: 4)
            .tint(LA.accent)
            .accessibilityLabel("启用进度")
          HStack {
            ForEach(1...4, id: \.self) { number in
              Text(setup.isComplete && number < 4 ? "✓" : "\(number)")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(number <= step || setup.isComplete ? Color.white : LA.muted)
                .frame(width: 28, height: 28)
                .background(number <= step || setup.isComplete ? LA.accent : LA.key, in: Circle())
                .frame(maxWidth: .infinity)
            }
          }.accessibilityHidden(true)
          if setup.isComplete {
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
              description("点下方按钮，长按地球键选择「恋爱键盘」。检测到完全访问已开启后，才会完成设置。")
              TextField("", text: $text)
                .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                .frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true)
              LAButton(title: "唤起键盘验证") { setup.prepare(); focused = true }
                .accessibilityIdentifier("keyboardSetupActivate")
              backLink("返回检查完全访问") { focused = false; readyToVerify = false }
            }
            if !setup.error.isEmpty { description(setup.error) }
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
      else { focused = false }
    }.onChange(of: setup.isComplete) { _, complete in
      if complete { focused = false }
    }
  }

  private func refresh() {
    guard setup.didReturnFromSettings(), !setup.isComplete else { return }
    if step == 1 { returnedAfterAdding = true }
    else if step == 2 { readyToVerify = true }
  }

  private func openSettings() {
    focused = false
    setup.willOpenSettings()
    model.openSettings()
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
    Button(title, action: action).font(.system(size: 13)).foregroundStyle(LA.muted)
  }
}
