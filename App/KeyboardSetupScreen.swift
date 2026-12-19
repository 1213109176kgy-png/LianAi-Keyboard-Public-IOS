import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @ObservedObject var setup: KeyboardSetupCoordinator
  @AppStorage("keyboard.setup.reminderStep.v1") private var savedStep = 1
  @State private var step = 1
  @State private var trial = ""
  @State private var issue = ""
  @FocusState private var tryingKeyboard: Bool
  private let titles = ["添加恋爱键盘", "允许完全访问", "切换到恋爱键盘", "按需开启 AI"]

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text("第 \(step) 步，共 4 步").font(.subheadline).foregroundStyle(LA.muted)
          ProgressView(value: Double(step), total: 4).tint(LA.accent)
          Text(titles[step - 1]).font(.system(size: 24, weight: .bold))
            .accessibilityIdentifier("keyboardSetupStatus")
          switch step {
          case 1:
            instruction("打开系统设置", "依次进入「设置 → 通用 → 键盘 → 键盘」。")
            instruction("添加输入法", "点「添加新键盘…」，在第三方键盘中选择「恋爱键盘」。已经添加过可以直接下一步。")
            settingsButton
          case 2:
            instruction("找到恋爱键盘", "进入「设置 → 通用 → 键盘 → 键盘」，点列表中的「恋爱键盘」。")
            instruction("打开允许完全访问", "将「允许完全访问」开关打开，再点系统弹窗里的「允许」。开关保持开启即可返回本 App。")
            instruction("这项权限有什么用", "联网 AI 等功能需要完全访问。请根据系统权限说明决定是否开启，也可以稍后设置。")
            settingsButton
          case 3:
            VStack(alignment: .leading, spacing: 10) {
              Text("先点输入框").font(.headline)
              HStack(spacing: 12) {
                Image(systemName: "keyboard").font(.title3).foregroundStyle(LA.accent)
                  .accessibilityHidden(true)
                TextField("试着输入「你好」", text: $trial)
                  .textFieldStyle(.plain).focused($tryingKeyboard).tint(LA.accent)
                  .accessibilityIdentifier("keyboardSetupTrialInput")
              }
              .padding(.horizontal, 16).frame(minHeight: 56)
              .background(LA.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
              .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(LA.accent.opacity(tryingKeyboard ? 0.9 : 0.32), lineWidth: tryingKeyboard ? 2 : 1))
              .contentShape(Rectangle()).onTapGesture { tryingKeyboard = true }
            }
            switchIllustration
            menuIllustration
            instruction("列表里找不到？", "返回第 1 步，确认已添加「恋爱键盘」。部分键盘将切换入口放在表情键上，可尝试长按表情键。")
            if tryingKeyboard {
              Button("收起键盘，继续看步骤") { tryingKeyboard = false }.foregroundStyle(LA.accent)
            }
          default:
            instruction("普通打字可以直接体验", "完成前面的设置后，可使用拼音、英文、数字和符号输入。")
            instruction("需要 AI 时再开通", "「帮你回」「超会说」可选择订阅套餐，或配置自己的大模型。现在也可以直接开始使用。")
            LAButton(title: "查看订阅套餐") { openAI(.subscription) }
              .accessibilityIdentifier("keyboardSetupSubscription")
            LAButton(title: "配置大模型", filled: false) { openAI(.models) }
              .accessibilityIdentifier("keyboardSetupModels")
          }
          if !issue.isEmpty { Text(issue).font(.footnote).foregroundStyle(.red) }
          Text("本页提供操作提醒，不自动检查系统设置。可随时返回或跳过。")
            .font(.footnote).foregroundStyle(LA.muted)
          LAButton(title: step == 4 ? "完成引导，开始使用" : "下一步") {
            tryingKeyboard = false
            if step == 4 { setup.finishReminderGuide(); model.dialog = nil }
            else { changeStep(step + 1) }
          }.accessibilityIdentifier(step == 4 ? "keyboardSetupFinish" : "keyboardSetupNext")
          if step > 1 {
            Button("上一步") { changeStep(step - 1) }.frame(maxWidth: .infinity)
              .foregroundStyle(LA.accent)
          }
        }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
      }.id(step).background(LA.background).foregroundStyle(LA.ink)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("键盘使用引导").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button("稍后设置") { tryingKeyboard = false; model.dialog = nil }
              .accessibilityIdentifier("keyboardSetupClose")
          }
        }
    }.onAppear {
      setup.cancelVerification()
      if let requested = model.reminderGuideEntryStep {
        model.reminderGuideEntryStep = nil
        changeStep(min(4, max(1, requested)))
      } else if model.returnedFromKeyboardAISetup {
        model.returnedFromKeyboardAISetup = false
        changeStep(4)
      } else if model.openAdditionSettingsOnPresentation {
        model.openAdditionSettingsOnPresentation = false
        changeStep(1)
      } else if model.openAccessCheckOnPresentation {
        model.openAccessCheckOnPresentation = false
        changeStep(2)
      } else { changeStep(min(4, max(1, savedStep))) }
    }
  }

  private func instruction(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.headline)
      Text(detail).font(.system(size: 15)).foregroundStyle(LA.muted).fixedSize(horizontal: false, vertical: true)
    }
  }

  private var switchIllustration: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("① 长按左下角的地球键，直到列表出现").font(.headline)
      GeometryReader { geometry in
        Image("KeyboardSwitchExample").resizable()
          .frame(width: geometry.size.width, height: geometry.size.width * 2622 / 1206)
          .frame(height: geometry.size.height, alignment: .bottom).clipped()
          .overlay(alignment: .bottomLeading) {
            Circle().stroke(Color.pink, lineWidth: 3)
              .frame(width: 42, height: 42)
              .offset(x: geometry.size.width * 0.104 - 21, y: 21 - geometry.size.width * 0.102)
          }
          .overlay(alignment: .bottomLeading) {
            Label("↙ 长按这里", systemImage: "hand.tap.fill")
              .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
              .padding(9).background(Color.pink, in: Capsule())
              .offset(x: geometry.size.width * 0.19, y: -geometry.size.width * 0.12)
          }
      }.aspectRatio(1.15, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityLabel("键盘截图。左下角地球形状的按键已用粉色圆圈标出，长按此键切换输入法。")
    }
  }

  private var menuIllustration: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("② 在列表中点「恋爱键盘」").font(.headline)
      VStack(spacing: 0) {
        Text("输入法列表（示意）").font(.caption).foregroundStyle(.secondary).padding(12)
        Divider()
        Text("简体中文 · 拼音").frame(maxWidth: .infinity, alignment: .leading).padding(14)
        Divider()
        HStack {
          Text("恋爱键盘").fontWeight(.bold)
          Spacer()
          Image(systemName: "hand.point.left.fill")
          Text("点这里").font(.caption.bold())
        }.foregroundStyle(Color.pink).padding(14).background(Color.pink.opacity(0.1))
        Divider()
        Text("English").frame(maxWidth: .infinity, alignment: .leading).padding(14)
      }.background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
      Text("列表名称和顺序可能不同，找到「恋爱键盘」即可。").font(.caption).foregroundStyle(LA.muted)
    }.accessibilityElement(children: .combine)
  }

  private var settingsButton: some View {
    LAButton(title: "打开系统设置") {
      tryingKeyboard = false
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
      UIApplication.shared.open(url) { opened in
        if !opened { issue = "请手动打开「设置 → 通用 → 键盘 → 键盘」。" }
      }
    }.accessibilityIdentifier("keyboardSetupSettings")
  }

  private func changeStep(_ next: Int) {
    tryingKeyboard = false
    issue = ""
    step = next
    savedStep = next
  }

  private func openAI(_ page: Page) {
    tryingKeyboard = false
    savedStep = 4
    model.dialog = nil
    model.openKeyboardAISetupPage(page)
  }
}
