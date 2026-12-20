import Foundation

public struct PromptCatalog: Decodable, Sendable {
  public struct Item: Decodable, Sendable {
    public let name, prompt: String
    public let id, body: String?
  }
  public static let key = "lianai"
  public let appKey: String
  public let revision: Int
  public let reply, polish, vision: String
  public let relations, replyStyles, polishStyles, knowledge: [Item]

  public static func decode(_ data: Data) throws -> Self {
    guard data.count <= 1_500_000 else { throw ClientError.message("配置过大") }
    let c = try JSONDecoder().decode(Self.self, from: data)
    guard c.appKey == key, c.revision >= 0,
          [c.relations,c.replyStyles,c.polishStyles].allSatisfy({ !$0.isEmpty }),
          [c.relations,c.replyStyles,c.polishStyles,c.knowledge].allSatisfy({ list in
            list.count <= 40 && Set(list.map(\.name)).count == list.count &&
              list.allSatisfy { !$0.name.isEmpty && $0.name != "自定义" }
          }), c.knowledge.allSatisfy({ item in
            guard let id = item.id, let body = item.body else { return false }
            return (id.hasPrefix("remote-") && !body.isEmpty) || AIKnowledge.allCases.contains { $0.documentID == id }
          }) else { throw ClientError.message("提示词配置无效") }
    return c
  }
  private static var file: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Product.group)?
      .appendingPathComponent("prompts-\(key).json")
  }
  @MainActor public static var current: Self? = cached()
  private static func cached() -> Self? {
    guard let file else { return nil }
    return try? decode(Data(contentsOf: file))
  }
  @MainActor public static func reload() { current = cached() ?? current }
  @MainActor public static func refresh() async {
    guard let file else { return }
    do {
      let url = Product.baseURL.appending(path: "prompts").appending(queryItems: [.init(name: "appKey", value: key)])
      let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { return }
      let next = try decode(data)
      guard next.revision > (current?.revision ?? -1) else { return }
      try data.write(to: file, options: .atomic)
      current = next
    } catch { /* Keep the last validated catalog when offline. */ }
  }
}

public struct PromptDefaults: Sendable {
  public let catalog: PromptCatalog?
  public init(_ catalog: PromptCatalog?) { self.catalog = catalog }
  public var relations: [String] { catalog?.relations.map(\.name) ?? Product.relations }
  public func styles(_ polish: Bool) -> [String] {
    (polish ? catalog?.polishStyles : catalog?.replyStyles)?.map(\.name) ?? Product.conversationStyles
  }
  public var editors: [(String,String)] {
    var rows = [("超会说","polish"), ("截图识别","vision")]
    for polish in [false,true] {
      for name in styles(polish) {
        rows.append(polish ? ("话术风格 · " + name,"polishStyles/" + name) : ("回复风格 · " + name,"replyStyles/" + name))
      }
    }
    if catalog == nil {
      for item in AIKnowledge.allCases {
        if let id = item.documentID { rows.append(("知识库 · " + item.title,"knowledge/" + id)) }
      }
    }
    for item in catalog?.knowledge ?? [] {
      if let id = item.id { rows.append(("知识库 · " + item.name,"knowledge/" + id)) }
    }
    return rows
  }
  public func storageKey(_ key: String) -> String {
    let parts = key.split(separator: "/", maxSplits: 1)
    guard parts.count == 2 else { return key }
    let rows: [PromptCatalog.Item]?
    switch parts[0] {
    case "relations": rows = catalog?.relations
    case "replyStyles": rows = catalog?.replyStyles
    case "polishStyles": rows = catalog?.polishStyles
    default: return key
    }
    guard let id = rows?.first(where: { $0.name == parts[1] })?.id else { return key }
    return String(parts[0]) + "/" + id
  }
  public func base(_ key: String) -> String {
    let name = String(key.drop(while: { $0 != "/" }).dropFirst())
    func pick(_ s: String?, _ fallback: String) -> String { s.flatMap { $0.isEmpty ? nil : $0 } ?? fallback }
    switch key.split(separator: "/").first {
    case "reply": return pick(catalog?.reply, Product.replyPrompt)
    case "polish": return pick(catalog?.polish, "你是恋爱沟通助手。")
    case "vision": return catalog?.vision ?? ""
    case "relations": return pick(catalog?.relations.first { $0.name == name }?.prompt, Product.relationPrompts[String(storageKey(key).dropFirst("relations/".count))] ?? name)
    case "knowledge": return catalog?.knowledge.first { $0.id == name }?.prompt ?? ""
    default:
      let list = key.hasPrefix("replyStyles/") ? catalog?.replyStyles : catalog?.polishStyles
      return pick(list?.first { $0.name == name }?.prompt, name)
    }
  }
  public func value(_ key: String, _ settings: Settings) -> String {
    if let user = settings.promptOverrides?[storageKey(key)] { return user }
    if key == "reply", settings.replyPrompt != Product.replyPrompt { return settings.replyPrompt }
    if key.hasPrefix("relations/") {
      let name = String(storageKey(key).dropFirst("relations/".count))
      if let old = settings.relationPrompts[name], old != Product.relationPrompts[name] { return old }
    }
    return base(key)
  }
}
extension Settings {
  public mutating func savePrompt(_ key: String, _ text: String?) {
    let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if promptOverrides == nil { promptOverrides = [:] }
    promptOverrides?[key] = trimmed.isEmpty ? nil : trimmed
    if key == "reply" { replyPrompt = Product.replyPrompt }
    if key.hasPrefix("relations/") {
      let name = String(key.dropFirst("relations/".count))
      relationPrompts[name] = Product.relationPrompts[name]
    }
  }
}
