import SwiftUI
import UIKit

struct KeyboardSetupScreen: View {
  @EnvironmentObject private var model: AppModel
  @ObservedObject var setup: KeyboardSetupCoordinator
  @AppStorage("keyboard.setup.reminderStep.v1") private var savedStep = 1
  @State private var step = 1
  @State private var focusRequest = 0
  @State private var issue = ""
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
            settingsButton
            instruction("添加输入法", "从设置首页进入「通用 → 键盘 → 键盘」，点「添加新键盘…」，选择「恋爱键盘」。")
          case 2:
            settingsButton
            instruction("找到恋爱键盘", "从设置首页进入「通用 → 键盘 → 键盘」，点「恋爱键盘」。")
            instruction("开启完全访问", "打开「允许完全访问」，在弹窗中点「允许」。")
          case 3:
            VStack(alignment: .leading, spacing: 10) {
              Button("先点输入框") { focusRequest += 1 }
                .buttonStyle(.plain).font(.headline)
              GuideTrialField(focusRequest: focusRequest)
                .frame(height: 56)
            }
            switchIllustration
            menuIllustration
          default:
            Text("订阅后可使用「帮你回」和「超会说」。普通打字无需订阅。")
              .font(.subheadline).foregroundStyle(LA.muted)
            LAButton(title: "订阅AI套餐") { openAI(.subscription) }
              .accessibilityIdentifier("keyboardSetupSubscription")
          }
          if !issue.isEmpty { Text(issue).font(.footnote).foregroundStyle(.red) }
          HStack(spacing: 12) {
            if step > 1 {
              LAButton(title: "上一步", filled: false) { changeStep(step - 1) }
                .frame(maxWidth: 104)
            }
            LAButton(title: step == 4 ? "已完成，开始使用" : "已完成，下一步") {
              if step == 4 { setup.finishReminderGuide(); model.dialog = nil }
              else { changeStep(step + 1) }
            }.accessibilityIdentifier(step == 4 ? "keyboardSetupFinish" : "keyboardSetupNext")
          }
        }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
      }.id(step).background(LA.background).foregroundStyle(LA.ink)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("键盘使用引导").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button("稍后设置") { model.dialog = nil }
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

  private static let keyboardExample: UIImage = {
    guard let source = UIImage(named: "KeyboardSwitchExample")?.cgImage else { return UIImage() }
    let h = min(source.height, Int(Double(source.width) / 1.34))
    let area = CGRect(x: 0, y: source.height - h, width: source.width, height: h)
    return UIImage(cgImage: source.cropping(to: area) ?? source)
  }()

  private var switchIllustration: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("① 长按左下角的地球键，直到列表出现").font(.headline)
      GeometryReader { geometry in
        Image(uiImage: Self.keyboardExample).resizable()
          .frame(width: geometry.size.width, height: geometry.size.height)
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
      }.aspectRatio(1.34, contentMode: .fit).allowsHitTesting(false).clipShape(RoundedRectangle(cornerRadius: 16))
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
    }.accessibilityElement(children: .combine)
  }

  private var settingsButton: some View {
    Button {
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
      UIApplication.shared.open(url) { opened in
        if !opened { issue = "请手动打开「设置 → 通用 → 键盘 → 键盘」。" }
      }
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "gearshape.fill").accessibilityHidden(true)
        Text("立即前往设置").font(.headline)
        Spacer()
        Image(systemName: "arrow.right").font(.headline).accessibilityHidden(true)
      }
      .foregroundStyle(Color.blue).padding(.horizontal, 16).frame(minHeight: 50)
      .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
      .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityHint("打开系统设置，返回后可继续当前步骤")
      .accessibilityIdentifier("keyboardSetupSettings")
  }

  private func changeStep(_ next: Int) {
    issue = ""
    step = next
    savedStep = next
  }

  private func openAI(_ page: Page) {
    savedStep = 4
    model.dialog = nil
    model.openKeyboardAISetupPage(page)
  }
}

private struct GuideTrialField: UIViewRepresentable {
  let focusRequest: Int

  final class Field: UITextField, UITextFieldDelegate {
    var handledRequest = 0
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      textField.resignFirstResponder()
      return true
    }
    func textFieldDidBeginEditing(_ textField: UITextField) { layer.borderWidth = 2 }
    func textFieldDidEndEditing(_ textField: UITextField) { layer.borderWidth = 1 }
  }

  func makeUIView(context: Context) -> Field {
    let field = Field(frame: .zero)
    field.handledRequest = focusRequest
    field.delegate = field
    field.accessibilityIdentifier = "keyboardSetupTrialInput"
    field.placeholder = "试着输入「你好」"
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.returnKeyType = .done
    field.tintColor = UIColor(LA.accent)
    field.backgroundColor = UIColor(LA.accent).withAlphaComponent(0.06)
    field.layer.cornerRadius = 16
    field.layer.borderColor = UIColor(LA.accent).withAlphaComponent(0.45).cgColor
    field.layer.borderWidth = 1
    let icon = UIImageView(image: UIImage(systemName: "keyboard"))
    icon.frame = CGRect(x: 0, y: 0, width: 52, height: 40)
    icon.contentMode = .center
    icon.isUserInteractionEnabled = false
    field.leftView = icon
    field.leftViewMode = .always
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return field
  }

  func updateUIView(_ field: Field, context: Context) {
    guard field.handledRequest != focusRequest else { return }
    field.handledRequest = focusRequest
    field.becomeFirstResponder()
  }
}
