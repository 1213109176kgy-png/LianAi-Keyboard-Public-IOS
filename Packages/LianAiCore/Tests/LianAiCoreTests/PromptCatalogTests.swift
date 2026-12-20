import XCTest
@testable import LianAiCore

final class PromptCatalogTests: XCTestCase {
  private func sample(_ key: String = "lianai", _ text: String = "后台") throws -> PromptCatalog {
    let raw = """
    {"appKey":"\(key)","revision":2,"reply":"\(text)","polish":"","vision":"视觉",
     "relations":[{"id":"朋友","name":"老友","prompt":"\(text)"}],
     "replyStyles":[{"name":"幽默","prompt":"回复"}],"polishStyles":[{"name":"幽默","prompt":"改写"}],
     "knowledge":[{"name":"新资料","id":"remote-test","prompt":"参考","body":"资料正文"}]}
    """
    return try PromptCatalog.decode(Data(raw.utf8))
  }
  func testUserOverrideSurvivesRemoteUpdateAndReset() throws {
    XCTAssertThrowsError(try sample("other"))
    let initial = PromptDefaults(try sample())
    var settings = Settings()
    XCTAssertEqual(initial.value("reply",settings),"后台")
    XCTAssertEqual(initial.value("replyStyles/幽默",settings),"回复")
    XCTAssertEqual(initial.value("polishStyles/幽默",settings),"改写")
    settings.relationPrompts["朋友"] = "旧版自定义"
    settings.savePrompt("reply", "用户")
    settings.savePrompt("replyStyles/幽默", "用户风格")
    settings = try JSONDecoder().decode(Settings.self,from: JSONEncoder().encode(settings))
    let next = PromptDefaults(try sample("lianai","更新"))
    XCTAssertEqual(next.value("relations/老友",settings),"旧版自定义")
    XCTAssertEqual(next.value("reply",settings),"用户")
    XCTAssertEqual(next.value("replyStyles/幽默",settings),"用户风格")
    settings.savePrompt("reply", nil)
    settings.savePrompt(next.storageKey("relations/老友"), nil)
    XCTAssertEqual(next.value("reply",settings),"更新")
    XCTAssertEqual(next.value("relations/老友",settings),"更新")
    XCTAssertEqual(PromptDefaults(nil).value("reply",settings),Product.replyPrompt)
  }
  @MainActor func testRemoteKnowledgeNeverReplacesLocalFile() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let previous = PromptCatalog.current
    defer { PromptCatalog.current = previous; try? FileManager.default.removeItem(at: folder) }
    let lib = KnowledgeLibrary(directory:folder,defaults:UserDefaults(suiteName:UUID().uuidString))
    PromptCatalog.current = try sample()
    try lib.select("remote-test")
    XCTAssertEqual(try lib.snapshot().document?.body,"资料正文")
    try lib.save(KnowledgeDocument(title:"新资料",body:"用户资料"))
    XCTAssertEqual(try lib.read().documents.count,2)
    PromptCatalog.current = nil
    let docs = try lib.read().documents
    XCTAssertEqual(docs.count,3)
    XCTAssertTrue(docs.contains { $0.body == "用户资料" })
    XCTAssertFalse(docs.contains { $0.id == "remote-test" })
  }
}
