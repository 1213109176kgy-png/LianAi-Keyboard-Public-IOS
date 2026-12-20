import LianAiCore
import SwiftUI
import struct StoreKit.Storefront

enum Page: String, CaseIterable {
  case home, test, profile, subscription, settings, layout, effects, auxiliary, management, models,
    optimize, clipboard, data, permissions, guide, about, knowledge
  var title: String {
    switch self {
    case .home: "首页"
    case .test: "键盘试用"
    case .profile: "个人中心"
    case .subscription: "订阅套餐"
    case .settings: "设置"
    case .layout: "布局和显示"
    case .effects: "按键效果"
    case .auxiliary: "辅助输入"
    case .management: "键盘管理"
    case .models: "大模型配置"
    case .optimize: "优化输入"
    case .clipboard: "剪贴板"
    case .data: "本机数据"
    case .permissions: "权限管理"
    case .guide: "使用指引"
    case .about: "关于我们"
    case .knowledge: "恋爱知识库"
    }
  }
}
enum Dialog: String, Identifiable {
  case login, logout, changePassword, deleteAccount, feedback, privacy, version, setup, microphone, voice
  var id: String { rawValue }
}
@MainActor
final class AppModel: ObservableObject {
  @Published var page: Page = .home
  @Published var dialog: Dialog?
  @Published var toast = ""
  @Published var subscription: Subscription?
  @Published var subscriptionFailed = false
  @Published var knowledgeDetail = false
  @Published var openingAppStore = false
  @Published private(set) var availableStoreVersion: String?
  private var checkedStoreCountry: String?
  private var nextStoreCheck = Date.distantPast
  let keyboardSetup = KeyboardSetupCoordinator()
  var returnedFromKeyboardAISetup = false
  private var keyboardAISetupPage: Page?
  func openKeyboardAISetupPage(_ destination: Page) {
    keyboardAISetupPage = destination
    navigate(destination)
  }
  func presentInitialKeyboardSetup() {
    #if DEBUG
    // Existing focused UI previews retain their own entry point. Normal launches
    // (including the onboarding UI test) always exercise the real first-run path.
    if ProcessInfo.processInfo.environment["LIANAI_PREVIEW_PAGE"] != nil { return }
    #endif
    if page != .subscription, !keyboardSetup.hasReadReminderGuide, dialog == nil { dialog = .setup }
  }
  var versionLabel: String {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    return "\(version)（\(build)）"
  }
  var knowledgeLeave: ((@escaping () -> Void) -> Void)?
  private var cloudReturnPage: Page = .settings
  func navigate(_ next: Page) {
    if next == .models { cloudReturnPage = page == .home ? .home : .settings }
    tab(next)
  }
  func back() {
    if page == .knowledge, let knowledgeLeave { knowledgeLeave({}); return }
    let parent: Page
    switch page {
    case .home, .profile, .test: parent = .home
    case .subscription, .settings, .about, .guide: parent = .profile
    case .models: parent = cloudReturnPage
    default: parent = .settings
    }
    let resumesSetup = keyboardAISetupPage == page
    if resumesSetup { keyboardAISetupPage = nil }
    withAnimation(.easeOut(duration: 0.2)) { page = parent }
    if resumesSetup {
      returnedFromKeyboardAISetup = true
      dialog = .setup
    }
  }
  func tab(_ next: Page) {
    let move: () -> Void = { [weak self] in withAnimation(.easeOut(duration: 0.2)) { self?.page = next } }
    if page == .knowledge && next != .knowledge, let knowledgeLeave { knowledgeLeave(move) }
    else { move() }
  }
  func notice(_ text: String) { toast = text }
  var reminderGuideEntryStep: Int?
  var openAdditionSettingsOnPresentation = false
  var openAccessCheckOnPresentation = false
  func openKeyboardSetup(openAdditionSettings: Bool = false, checkAccess: Bool = false, reminderStep: Int? = nil) {
    reminderGuideEntryStep = reminderStep
    openAdditionSettingsOnPresentation = openAdditionSettings
    openAccessCheckOnPresentation = checkAccess
    keyboardSetup.restartVerificationIfCompleted()
    dialog = .setup
  }
  func openSettings() {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    UIApplication.shared.open(url)
  }
  func refreshStoreVersion() async {
    let storefront = await Storefront.current
    let country = storefront.flatMap { Locale(identifier: "und_" + $0.countryCode).region?.identifier }
      ?? Locale.current.region?.identifier ?? "CN"
    guard !Task.isCancelled else { return }
    if checkedStoreCountry != country {
      availableStoreVersion = nil
      checkedStoreCountry = country
      nextStoreCheck = .distantPast
    } else if Date() < nextStoreCheck { return }
    guard let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
      let bundleID = Bundle.main.bundleIdentifier else { return }
    do {
      let version = try await AppStoreUpdate.availableVersion(
        bundleID: bundleID, country: country, installedVersion: installed)
      guard !Task.isCancelled, checkedStoreCountry == country else { return }
      availableStoreVersion = version
      nextStoreCheck = Date().addingTimeInterval(15 * 60)
    } catch {
      guard !Task.isCancelled, checkedStoreCountry == country else { return }
      nextStoreCheck = Date().addingTimeInterval(30)
    }
  }
  func openAppStore() {
    guard !openingAppStore else { return }
    openingAppStore = true
    Task {
      defer { openingAppStore = false }
      do {
        let url = try await AppStoreUpdate.pageURL(
          bundleID: Bundle.main.bundleIdentifier ?? "com.lianai.keyboard.ios",
          configuredID: Bundle.main.object(forInfoDictionaryKey: "AppStoreID") as? String,
          country: checkedStoreCountry ?? Locale.current.region?.identifier ?? "CN")
        guard await UIApplication.shared.open(url) else {
          notice("无法打开 App Store，请稍后重试")
          return
        }
        if dialog == .version { dialog = nil }
      } catch let error as ClientError { notice(error.localizedDescription) }
      catch { notice("暂时无法连接 App Store，请检查网络后重试") }
    }
  }
  func refreshSubscription() async {
    let store = SharedStore.shared
    guard let token = store.token() else {
      subscription = nil
      subscriptionFailed = false
      return
    }
    let user = store.user?.id
    do {
      let value = try await APIClient.shared.subscription(token: token)
      guard user == store.user?.id, store.token() == token else { return }
      subscription = value
      subscriptionFailed = false
    } catch {
      guard user == store.user?.id, store.token() == token else { return }
      subscription = nil
      subscriptionFailed = true
    }
  }
  func handle(_ url: URL) {
    let defaults = UserDefaults(suiteName: Product.group)
    defaults?.removeObject(forKey: "requestedDestination")
    defaults?.removeObject(forKey: "keyboardSubscriptionExpiry")
    if PaymentPolicy.isReturn(url) {
      tab(.profile)
      navigate(.subscription)
    } else if url.scheme == "lianai", url.host == "voice" {
      dialog = .voice
    } else if url.scheme == "lianai", url.host == "setup" {
      openKeyboardSetup()
    } else if url.scheme == "lianai", url.host == "models" {
      navigate(.models)
    } else if url.scheme == "lianai", url.host == "subscription" {
      if dialog == .setup { dialog = nil }
      navigate(.subscription)
    }
  }
  func resumeKeyboardRequest() {
    let defaults = UserDefaults(suiteName: Product.group)
    guard let destination = defaults?.string(forKey: "requestedDestination"),
      ["voice", "models", "subscription", "setup"].contains(destination),
      let url = URL(string: "lianai://" + destination)
    else { return }
    if destination == "subscription", let expiry = defaults?.object(forKey: "keyboardSubscriptionExpiry") as? Date,
      expiry <= Date() {
      defaults?.removeObject(forKey: "requestedDestination")
      defaults?.removeObject(forKey: "keyboardSubscriptionExpiry")
      return
    }
    handle(url)
  }
}
@main
struct LianAiApp: App {
  @StateObject private var store = SharedStore.shared
  @StateObject private var model = AppModel()
  var body: some Scene {
    WindowGroup {
      RootView().environmentObject(store).environmentObject(model).preferredColorScheme(
        store.settings.theme == "自适应系统" ? nil : store.settings.theme == "暗黑模式" ? .dark : .light
      ).onOpenURL { model.handle($0) }
    }
  }
}
