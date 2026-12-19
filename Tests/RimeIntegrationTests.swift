import XCTest
import LianAiCore

@testable import LianAiKeyboard

@MainActor
final class RimeIntegrationTests: XCTestCase {
  func testLongCompositionAndEveryBackspaceKeepFullInputOnBothLayouts() throws {
    let runtime = RimeRuntime()
    defer { runtime.close() }
    let phrase = "nihaojintiantianqihenhao"
    for nineKey in [false, true] {
      runtime.start(nineKey: nineKey)
      XCTAssertTrue(runtime.ready, runtime.error)
      let keys = nineKey ? InputLexicon.code(phrase) : phrase
      var expected = ""
      for key in keys {
        expected.append(key)
        XCTAssertNil(runtime.key(String(key)), "连续输入时不应提前上屏")
        XCTAssertEqual(runtime.raw, expected)
      }
      while !expected.isEmpty {
        let visible = runtime.displayPreedit.filter { !$0.isWhitespace && $0 != "'" }
        let normalized = nineKey && visible.allSatisfy(\.isLetter) ? InputLexicon.code(visible) : visible
        XCTAssertEqual(normalized, expected, "长串拼音不能省略或改写任一按键")
        XCTAssertNil(runtime.delete())
        expected.removeLast()
        XCTAssertEqual(runtime.raw, expected, "退格每次只能删除一个按键")
      }
      XCTAssertTrue(runtime.displayPreedit.isEmpty)
      XCTAssertTrue(runtime.candidates.isEmpty)
    }
  }

  func testRepeatedChineseSelectionsStartFreshAfterLayoutChange() throws {
    let runtime = RimeRuntime()
    defer { runtime.close() }
    for nineKey in [true, false, true] {
      runtime.start(nineKey: nineKey)
      XCTAssertTrue(runtime.ready, runtime.error)
      for _ in 0..<3 {
        for key in (nineKey ? "64426" : "nihao") {
          XCTAssertNil(runtime.key(String(key)))
          if nineKey { runtime.more() }
        }
        let word = try XCTUnwrap(runtime.candidates.first { $0.text == "你好" })
        XCTAssertEqual(runtime.choose(word.index), "你好")
        XCTAssertTrue(runtime.raw.isEmpty && runtime.displayPreedit.isEmpty && runtime.candidates.isEmpty)
      }
    }
  }

  func testEnglishCompletionsPreserveTypedTextAsPrefixChanges() {
    for prefix in ["hi", "OK", "yes", "He", "HEL", "hell", "hello", "hell", "he"] {
      let choices = InputLexicon.completions(prefix, custom: [])
      XCTAssertEqual(choices.first, prefix, "英文候选不能替换原始输入")
      XCTAssertEqual(Set(choices.map { $0.lowercased() }).count, choices.count)
      if prefix.lowercased().hasPrefix("he") {
        XCTAssertTrue(choices.contains { $0.lowercased() == "hello" })
      }
    }
  }

  func testCustomAndLearnedEnglishCompletionsRequireExplicitSelection() {
    let custom = ["hello", "Hello", "hero", "HE", "help", "help me"]
    for prefix in ["h", "he", "He", "HE", "hE", "HeL", "hell", "hello", "hellp"] {
      let choices = InputLexicon.completions(prefix, custom: custom,
                                            learned: ["hello": 30, "hero": 40])
      XCTAssertEqual(choices.first, prefix,
                     "空格或回车必须提交原文，不可用自定义词或补全词替换")
      XCTAssertEqual(Set(choices.map { $0.lowercased() }).count, choices.count,
                     "原文、自定义词和词典匹配应大小写无关去重")
    }
    let choices = InputLexicon.completions("he", custom: custom)
    XCTAssertEqual(Array(choices.prefix(3)), ["he", "hello", "hero"])
    XCTAssertTrue(choices.contains("help me"), "自定义短语仍应可手动选择")
    XCTAssertEqual(InputLexicon.completions("He", custom: ["hello"]).prefix(2), ["He", "Hello"])
    XCTAssertEqual(InputLexicon.completions("HE", custom: ["hello"]).prefix(2), ["HE", "HELLO"])
  }

  func testBundledReadingDataAndEnglishDictionary() {
    XCTAssertEqual(InputLexicon.reading("你好", digits: "64426"), "ni hao")
    XCTAssertEqual(InputLexicon.reading("重庆", digits: "246647464"), "chong qing")
    XCTAssertEqual(InputLexicon.reading("今天天气很好", digits: "jintiantianqihenhao"), "jin tian tian qi hen hao")
    XCTAssertTrue(InputLexicon.completions("hell", custom: []).contains("hello"))
    XCTAssertTrue(InputLexicon.completions("hellp", custom: []).contains("hello"))
    XCTAssertEqual(
      InputLexicon.completions("he", custom: [], learned: ["hero": 10]).dropFirst().first, "hero")
  }
  func testNineKeyChatInitialsAreDerivedFromReadingsAndRemainDistinct() {
    for (initials, expected) in [("hh", "哈哈"), ("hh", "很好"), ("bnml", "帮你买了"),
                                 ("wa", "晚安"), ("mtj", "明天见"), ("djl", "到家了")] {
      let matches = InputLexicon.abbreviatedChinese(InputLexicon.code(initials))
      XCTAssertEqual(Set(matches).count, matches.count)
      XCTAssertTrue(matches.contains(expected), "简拼 \(initials) 未匹配 \(expected)")
    }
    XCTAssertTrue(InputLexicon.abbreviatedChinese("4").isEmpty)
    XCTAssertTrue(InputLexicon.abbreviatedChinese("64426").isEmpty)
    XCTAssertTrue(InputLexicon.abbreviatedChinese("hi").isEmpty)
  }
  func testBundledTwentySixKeyProducesRealChineseCandidatesAndCommits() throws {
    let runtime = RimeRuntime()
    runtime.start(nineKey: false)
    defer { runtime.close() }
    XCTAssertTrue(runtime.ready, runtime.error)
    for key in "nihao" { _ = runtime.key(String(key)) }
    XCTAssertFalse(runtime.preedit.isEmpty)
    XCTAssertTrue(
      runtime.candidates.contains { $0.text.contains("你好") },
      "Expected 你好 in bundled Rime candidates")
    let candidate = try XCTUnwrap(runtime.candidates.first { $0.text.contains("你好") })
    XCTAssertEqual(runtime.choose(candidate.index), candidate.text)
  }
  func testBundledNineKeyAndDeletePreserveComposition() throws {
    let runtime = RimeRuntime()
    runtime.start(nineKey: true)
    defer { runtime.close() }
    XCTAssertTrue(runtime.ready, runtime.error)
    _ = runtime.key("6")
    _ = runtime.key("4")
    XCTAssertFalse(runtime.candidates.isEmpty)
    XCTAssertFalse(runtime.displayPreedit.contains(where: \.isNumber))
    XCTAssertTrue(runtime.candidates.contains { $0.text == "你" })
    _ = runtime.delete()
    XCTAssertEqual(runtime.raw, "6")
    runtime.clear()
    XCTAssertTrue(runtime.preedit.isEmpty)
  }
  func testCandidatePaginationDoesNotCommitOrMutateInput() {
    let runtime = RimeRuntime()
    runtime.start(nineKey: true)
    defer { runtime.close() }
    _ = runtime.key("6")
    _ = runtime.key("4")
    let before = runtime.raw
    runtime.more()
    XCTAssertEqual(runtime.raw, before)
    XCTAssertGreaterThan(runtime.candidates.count, 9)
  }
}

extension RimeIntegrationTests {
  func testBundledAndroidPredictionIndexesProduceRealChineseAndEnglishSuggestions() async throws {
    let initial = InputLexicon.preparePredictions()
    let simultaneous = InputLexicon.preparePredictions()
    XCTAssertEqual(initial, simultaneous, "连续展开键盘不得重复读取联想词库")
    await initial.value
    let base = try XCTUnwrap(InputLexicon.predictionBase)
    let enhanced = try XCTUnwrap(InputLexicon.predictionEnhanced)
    XCTAssertEqual(base.count, 90_217)
    XCTAssertEqual(enhanced.count, 104_730)
    let values = PredictionEngine.suggestions(tokens: ["你好"], base: base, enhanced: enhanced, learned: [])
    XCTAssertFalse(values.isEmpty)
    XCTAssertLessThanOrEqual(values.count, 6)
    XCTAssertEqual(PredictionEngine.suggestions(tokens: ["good"], base: base, enhanced: enhanced, learned: []).first, "morning")
    XCTAssertEqual(InputLexicon.preparePredictions(), initial, "再次打开应复用已加载的词库")
  }
}

@MainActor
final class KeyboardTypingLatencyTests: XCTestCase {
  func testBundledT9KeyAndCandidateWindowLatency() {
    measureRun("initial")
    measureRun("reopen")
  }
  private func measureRun(_ phase: String) {
    let runtime = RimeRuntime()
    let startup = ProcessInfo.processInfo.systemUptime
    runtime.start(nineKey: true)
    let startupMs = (ProcessInfo.processInfo.systemUptime - startup) * 1000
    defer { runtime.close() }
    XCTAssertTrue(runtime.ready, runtime.error)
    var keys: [Double] = [], windows: [Double] = []
    for word in ["64426", "9664486", "744543", "246647464", "2345464", "9434878"] {
      runtime.clear()
      for digit in word {
        let start = ProcessInfo.processInfo.systemUptime
        _ = runtime.key(String(digit))
        let keyed = ProcessInfo.processInfo.systemUptime
        runtime.more()
        let expanded = ProcessInfo.processInfo.systemUptime
        keys.append((keyed - start) * 1000)
        windows.append((expanded - keyed) * 1000)
      }
      XCTAssertFalse(runtime.candidates.isEmpty)
    }
    func percentile(_ values: [Double], _ p: Double) -> Double {
      let sorted = values.sorted(); return sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * p))]
    }
    print("TYPING_LATENCY phase=\(phase) startup_ms=\(startupMs) key_p50_ms=\(percentile(keys, 0.5)) key_p95_ms=\(percentile(keys, 0.95)) key_max_ms=\(keys.max()!) window_p50_ms=\(percentile(windows, 0.5)) window_p95_ms=\(percentile(windows, 0.95)) window_max_ms=\(windows.max()!) count=\(keys.count)")
  }
}

extension RimeIntegrationTests {
  func testCachedReadingsKeepPolyphonicContextAndIndexedEnglishRanking() {
    for _ in 0..<3 {
      XCTAssertEqual(InputLexicon.reading("重", digits: "24664"), "chong")
      XCTAssertEqual(InputLexicon.reading("重", digits: "94664"), "zhong")
      XCTAssertTrue(InputLexicon.completions("HEL", custom: []).contains("HELLO"))
      XCTAssertTrue(InputLexicon.completions("hellp", custom: []).contains("hello"))
      XCTAssertEqual(InputLexicon.completions("he", custom: [], learned: ["hero": 10]).dropFirst().first, "hero")
      XCTAssertEqual(InputLexicon.completions("he", custom: ["Hero", "hero"]).filter { $0.lowercased() == "hero" }.count, 1)
      XCTAssertTrue(InputLexicon.completions("thank y", custom: []).contains("thank you"))
    }
  }
}
