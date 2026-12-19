import Foundation
import LianAiCore
import UIKit

/// Deterministic service responses for isolated UI tests; no test transport or
/// test launch configuration exists in Release builds.
@MainActor
enum KeyboardUITestSupport {
  #if DEBUG
  private static let scenarioKey = "keyboard.uiTest.scenario"
  private static var scenario: String? {
    let defaults = UserDefaults(suiteName: Product.group)
    guard (defaults?.double(forKey: scenarioKey + ".expires") ?? 0) > Date().timeIntervalSince1970 else { return nil }
    return defaults?.string(forKey: scenarioKey)
  }
  static func bootstrap() {
    #if targetEnvironment(simulator)
    if ProcessInfo.processInfo.environment["LIANAI_IMPORT_FIXTURE"] == "1" {
      let file = URL.documentsDirectory.appending(path: "知识库导入验收.md")
      try? Data("导入的完整正文".utf8).write(to: file, options: .withoutOverwriting)
    }
    #endif
    // Only an explicitly launched Debug typing test changes these preferences.
    // The extension reloads this shared snapshot when the host opens the field.
    if let layout = ProcessInfo.processInfo.environment["LIANAI_TYPING_UI_TEST_LAYOUT"],
      ["九宫格拼音", "26键全键盘拼音"].contains(layout) {
      var settings = Settings()
      settings.layout = layout
      settings.capitalize = false
      settings.predictions = false
      settings.predictionLearning = false
      settings.volume = 0
      if ProcessInfo.processInfo.environment["LIANAI_TYPING_UI_TEST_CUSTOM_WORDS"] == "1" {
        settings.typing = [Word(term: "hello"), Word(term: "你好", hint: "nihao")]
      }
      SharedStore.shared.settings = settings
    }
    // Live result-page reviews can seed benign source text from the host app
    // without switching the network transport or importing a runner clipboard.
    if let source = ProcessInfo.processInfo.environment["LIANAI_REVIEW_SOURCE"], !source.isEmpty {
      UIPasteboard.general.string = source
    }
    guard let scenario = ProcessInfo.processInfo.environment["LIANAI_AI_UI_TEST"],
      ["success", "failure", "timeout", "no_model", "slow", "long"].contains(scenario) else {
        UserDefaults(suiteName: Product.group)?.removeObject(forKey: scenarioKey)
        UserDefaults(suiteName: Product.group)?.removeObject(forKey: scenarioKey + ".expires")
        if SharedStore.shared.settings.endpoint?.url == "https://keyboard-ui-test.invalid/v1" {
          SharedStore.shared.settings.endpoint = nil
        }
        return
      }
    UserDefaults(suiteName: Product.group)?.set(scenario, forKey: scenarioKey)
    UserDefaults(suiteName: Product.group)?.set(Date().timeIntervalSince1970 + 300, forKey: scenarioKey + ".expires")
    UserDefaults(suiteName: Product.group)?.removeObject(forKey: "requestedDestination")
    let store = SharedStore.shared
    var settings = Settings()
    if scenario != "no_model" {
      var endpoint = Endpoint()
      endpoint.url = "https://keyboard-ui-test.invalid/v1"
      endpoint.model = "fixture-model"
      settings.endpoint = endpoint
    }
    store.settings = settings
    UIPasteboard.general.string = "明天一起吃饭吗？"
  }
  static func client() -> APIClient {
    guard let scenario else { return .shared }
    return APIClient(transport: KeyboardUIFixtureTransport(scenario: scenario))
  }
  static func modelKey() -> String? {
    scenario != nil ? "ui-fixture-key" : SecretStore.read(key: "modelKey")
  }
  static func requestToken(_ token: String?) -> String? { scenario == nil ? token : nil }
  #else
  static func bootstrap() {}
  static func client() -> APIClient { .shared }
  static func modelKey() -> String? { SecretStore.read(key: "modelKey") }
  static func requestToken(_ token: String?) -> String? { token }
  #endif
}
#if DEBUG
private actor KeyboardUIFixtureTransport: HTTPTransport {
  let scenario: String
  init(scenario: String) { self.scenario = scenario }
  func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    guard request.url?.host == "keyboard-ui-test.invalid", request.httpMethod == "POST",
      let data = request.httpBody,
      let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let messages = body["messages"] as? [[String: Any]],
      messages.count == 2
    else { throw ClientError.message("UI fixture received an invalid AI request") }
    let vision = messages.last?["content"] as? [[String: Any]]
    if let vision {
      guard let image = vision.first?["image_url"] as? [String: String],
        let url = image["url"], url.hasPrefix("data:image/jpeg;base64,"),
        let bytes = Data(base64Encoded: String(url.dropFirst("data:image/jpeg;base64,".count))), bytes.count > 100
      else { throw ClientError.message("Invalid screenshot payload") }
    } else {
      guard let text = messages.last?["content"] as? String, !text.isEmpty else { throw ClientError.message("Empty AI source") }
    }
    try await Task.sleep(for: .milliseconds(scenario == "slow" ? 3000 : 350))
    if scenario == "timeout" { throw URLError(.timedOut) }
    let response: Data
    let status: Int
    if scenario == "failure" {
      status = 503
      response = Data(#"{"message":"测试服务暂不可用，请重试"}"#.utf8)
    } else {
      status = 200
      let system = messages[0]["content"] as? String ?? ""
      let source = messages.last?["content"] as? String ?? ""
      let title = source.contains("视觉模型对聊天截图") ? "截图回复" : system.contains("请针对对方消息") ? "回复" : "话术"
      let values = ["第一条" + title, "第二条" + title, "第三条" + title].map {
        scenario == "long" ? $0 + "：" + String(repeating: "谢谢你认真告诉我你的想法，我会好好考虑，也想听听你的建议。", count: 4) : $0
      }
      let payload: Any = vision == nil ? values : ["scenario": "朋友", "analysis": "测试截图识别", "replies": ["第一条截图回复", "第二条截图回复", "第三条截图回复"]]
      let content = String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8)!
      response = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": content]]]])
    }
    return (response, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}
#endif
