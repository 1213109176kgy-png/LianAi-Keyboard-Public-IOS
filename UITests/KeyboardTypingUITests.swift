import XCTest

@MainActor
final class KeyboardTypingUITests: XCTestCase {
  nonisolated override func setUpWithError() throws { continueAfterFailure = false }
  private func capture(_ name: String, in app: XCUIApplication) {
    let frame = XCTAttachment(screenshot: app.screenshot())
    frame.name = name
    frame.lifetime = .keepAlways
    add(frame)
  }
  private func openKeyboard(layout: String = "九宫格拼音", customWords: Bool = false,
                            clipboard: String? = nil, sendTest: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["LIANAI_PREVIEW_PAGE"] = "test"
    app.launchEnvironment["LIANAI_TYPING_UI_TEST_LAYOUT"] = layout
    if sendTest {
      app.launchEnvironment["LIANAI_SEND_TEST"] = "1"
      app.launchEnvironment["LIANAI_AI_UI_TEST"] = "success"
    }
    if customWords { app.launchEnvironment["LIANAI_TYPING_UI_TEST_CUSTOM_WORDS"] = "1" }
    if let clipboard { app.launchEnvironment["LIANAI_REVIEW_SOURCE"] = clipboard }
    app.launch()
    XCTAssertTrue(app.buttons["试用键盘"].waitForExistence(timeout: 10))
    app.buttons["试用键盘"].tap()
    let keys = app.otherElements["keyboardTypingKeys"]
    if !keys.waitForExistence(timeout: 3) {
      let welcome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Continue", "继续"])).firstMatch
      if welcome.exists { welcome.tap() }
      let globe = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next keyboard", "下一个键盘", "下一键盘"])).firstMatch
      if !keys.exists && globe.exists {
        globe.press(forDuration: 1)
        let choice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恋爱键盘")).firstMatch
        if choice.waitForExistence(timeout: 3) { choice.tap() }
      }
    }
    XCTAssertTrue(keys.waitForExistence(timeout: 8), app.debugDescription)
    if layout == "九宫格拼音" {
      XCTAssertTrue(app.buttons["t9Key.6"].exists, "应以九键拼音启动：\(app.debugDescription)")
    } else {
      XCTAssertTrue(keys.buttons.matching(NSPredicate(format: "label ==[c] %@", "q")).firstMatch.exists,
                    "应以26键拼音启动：\(app.debugDescription)")
      XCTAssertEqual(app.buttons["keyboardLanguageSwitch"].label, "切换到英文", "必须测试中文26键")
    }
    if !sendTest { assertInput("", in: app) }
    return app
  }

  private func assertInput(_ expected: String, in app: XCUIApplication, line: UInt = #line) {
    app.assertTrialText(expected, line: line)
  }

  private func type(_ text: String, in app: XCUIApplication, nineKey: Bool) {
    let keys = app.otherElements["keyboardTypingKeys"]
    for character in text {
      let button = nineKey ? app.buttons["t9Key.\(character)"]
        : keys.buttons.matching(NSPredicate(format: "label ==[c] %@", String(character))).firstMatch
      XCTAssertTrue(button.isHittable, "按键不可点：\(character)")
      button.tap()
    }
  }

  private func normalizedComposition(_ text: String, nineKey: Bool) -> String {
    let compact = text.lowercased().filter { !$0.isWhitespace && $0 != "'" }
    guard nineKey else { return compact }
    let groups = ["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"]
    return compact.map { character in
      groups.firstIndex(where: { $0.contains(character) }).map { String($0 + 2) } ?? String(character)
    }.joined()
  }

  private func assertComposition(_ expected: String, after prefix: String, in app: XCUIApplication,
                                 nineKey: Bool, line: UInt = #line) {
    app.assertTrialText(prefix + expected, line: line) { [self] value in
      value.hasPrefix(prefix) &&
        normalizedComposition(String(value.dropFirst(prefix.count)), nineKey: nineKey) == expected
    }
  }

  private func checkLongChineseComposition(nineKey: Bool) {
    let app = openKeyboard(layout: nineKey ? "九宫格拼音" : "26键全键盘拼音")
    let originalSpace = app.buttons["keyboardSpace"].frame
    type(nineKey ? "64426" : "nihao", in: app, nineKey: nineKey)
    let candidate = app.scrollViews["keyboardCandidateScroll"].buttons["你好"]
    let found = candidate.waitForExistence(timeout: 4)
    if !found { capture("首次拼音未出现你好", in: app) }
    XCTAssertTrue(found, "预期你好，输入框为 \(app.textViews["trialInput"].value as? String ?? "")")
    XCTAssertEqual(app.buttons["keyboardSpace"].frame.midY, originalSpace.midY, accuracy: 1,
                   "拼音及候选出现后不能挪动字母区")
    candidate.tap()
    assertInput("你好", in: app)
    XCTAssertFalse(app.scrollViews["keyboardCandidateScroll"].exists)

    let phrase = "nihaojintiantianqihenhao"
    let input = nineKey ? normalizedComposition(phrase, nineKey: true) : phrase
    var typed = ""
    for character in input {
      type(String(character), in: app, nineKey: nineKey)
      typed.append(character)
      assertComposition(typed, after: "你好", in: app, nineKey: nineKey)
      XCTAssertFalse(app.buttons["QAQ"].exists)
    }
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = nineKey ? "九键-完整长组合串" : "26键中文-完整长组合串"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    while !typed.isEmpty {
      app.buttons["⌫"].tap()
      typed.removeLast()
      assertComposition(typed, after: "你好", in: app, nineKey: nineKey)
    }
    assertInput("你好", in: app)
    XCTAssertFalse(app.scrollViews["keyboardCandidateScroll"].exists, "删完组合串必须移除旧候选")
    app.buttons["⌫"].tap()
    assertInput("你", in: app)
    type(nineKey ? "426" : "hao", in: app, nineKey: nineKey)
    let hao = app.scrollViews["keyboardCandidateScroll"].buttons["好"]
    XCTAssertTrue(hao.waitForExistence(timeout: 3))
    hao.tap()
    assertInput("你好", in: app)
  }

  func testNineKeyLongCompositionAndEveryBackspacePreserveCommittedText() {
    checkLongChineseComposition(nineKey: true)
  }

  func testChineseFullKeyboardLongCompositionAndEveryBackspacePreserveCommittedText() {
    checkLongChineseComposition(nineKey: false)
  }

  func testKaomojiCommitsCompositionOnceAndDoesNotResurrectIt() {
    let app = openKeyboard()
    type("64", in: app, nineKey: true)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let committed = strip.buttons.element(boundBy: 0).label
    XCTAssertFalse(committed.isEmpty)
    XCTAssertFalse(app.buttons["QAQ"].exists)
    app.buttons["^_^"].tap()
    XCTAssertTrue(app.buttons["QAQ"].waitForExistence(timeout: 3))
    app.buttons["QAQ"].tap()
    assertInput(committed + "QAQ", in: app)
    XCTAssertFalse(app.buttons["QAQ"].exists, "选取后必须收起面板")
    XCTAssertFalse(strip.exists, "颜文字插入后不能保留旧拼音候选")
    type("64", in: app, nineKey: true)
    app.buttons["重输"].tap()
    assertInput(committed + "QAQ", in: app)
    app.buttons["123"].tap()
    app.buttons["7"].tap()
    assertInput(committed + "QAQ7", in: app)
    app.buttons["拼音"].tap()
    XCTAssertFalse(strip.exists)
    app.buttons["⌫"].tap()
    assertInput(committed + "QAQ", in: app)
  }

  func testLongPressReturnCommitsCompositionBeforeNewline() {
    let app = openKeyboard()
    type("64426", in: app, nineKey: true)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let committed = strip.buttons.element(boundBy: 0).label
    XCTAssertFalse(committed.isEmpty)
    app.buttons["keyboardEnter"].press(forDuration: 0.8)
    assertInput(committed + "\n", in: app)
    XCTAssertFalse(strip.exists, "长按回车不能留下旧组合串")
    type("64", in: app, nineKey: true)
    XCTAssertTrue(strip.buttons["你"].waitForExistence(timeout: 3))
    strip.buttons["你"].tap()
    assertInput(committed + "\n你", in: app)
  }

  func testRemovingSpellingFilterKeepsVisibleFirstCandidateAndSpaceConsistent() {
    let app = openKeyboard()
    type("4664", in: app, nineKey: true)
    XCTAssertTrue(app.buttons["gong"].waitForExistence(timeout: 3))
    app.buttons["gong"].tap()
    app.buttons["⌫"].tap()
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let visibleFirst = strip.buttons.element(boundBy: 0)
    XCTAssertTrue(visibleFirst.isHittable)
    let expected = visibleFirst.label
    XCTAssertFalse(expected.isEmpty)
    app.buttons["keyboardSpace"].tap()
    assertInput(expected, in: app)
    XCTAssertFalse(strip.exists)
  }

  func testDeleteHoldStopsOnReleaseAndNextKeyIsNotDeleted() {
    let app = openKeyboard(layout: "26键全键盘拼音")
    app.buttons["keyboardLanguageSwitch"].tap()
    let word = String(repeating: "wm", count: 18)
    type(word, in: app, nineKey: false)
    assertInput(word, in: app)
    app.buttons["⌫"].press(forDuration: 0.95)
    let remaining = app.textViews["trialInput"].value as? String ?? ""
    XCTAssertGreaterThan(remaining.count, 0, "必须保留足够文字，才能检测释放后是否仍在删除")
    XCTAssertLessThan(remaining.count, word.count - 1, "长按应连续删除多个字符")
    XCTAssertTrue(word.hasPrefix(remaining))
    let keepsDeleting = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", remaining),
                                                 object: app.textViews["trialInput"])
    keepsDeleting.isInverted = true
    XCTAssertEqual(XCTWaiter.wait(for: [keepsDeleting], timeout: 0.6), .completed,
                   "释放删除键后应立即停止")
    type("q", in: app, nineKey: false)
    assertInput(remaining + "q", in: app)
    app.buttons["keyboardSpace"].tap()
    assertInput(remaining + "q ", in: app)
  }

  func testMixedCandidatesAndExplicitKaomoji() {
    let app = openKeyboard()
    let kaomoji = app.buttons["QAQ"]
    XCTAssertFalse(kaomoji.exists)
    app.buttons["^_^"].tap()
    XCTAssertTrue(kaomoji.waitForExistence(timeout: 3))
    var committed = ""
    for (digits, word) in [("65", "OK"), ("937", "yes"), ("44", "hi"), ("2665", "cool")] {
      for digit in digits { app.buttons["t9Key.\(digit)"].tap() }
      let candidate = app.scrollViews["keyboardCandidateScroll"].buttons[word]
      XCTAssertTrue(candidate.waitForExistence(timeout: 3), app.debugDescription)
      if digits == "44" {
        capture("九键-中文简拼与英文hi", in: app)
        XCTAssertTrue(app.scrollViews["keyboardCandidateScroll"].buttons["哈哈"].exists)
      }
      XCTAssertFalse(kaomoji.exists, "继续打字必须收起颜文字")
      let first = app.scrollViews["keyboardCandidateScroll"].buttons.element(boundBy: 0).label
      XCTAssertTrue(first.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) },
                    "日常英文混排时仍须保留首位中文候选，实测首项为 \(first)")
      XCTAssertTrue(candidate.isHittable)
      candidate.tap()
      committed += word
      assertInput(committed, in: app)
    }
    app.buttons["t9Key.6"].tap()
    app.buttons["t9Key.4"].tap()
    app.buttons["重输"].tap()
    assertInput(committed, in: app)
    XCTAssertFalse(app.scrollViews["keyboardCandidateScroll"].exists)
    app.buttons["⌫"].tap()
    assertInput(String(committed.dropLast()), in: app)
  }

  func testTwentySixKeyMixedEnglishAndCustomWordCommit() {
    let app = openKeyboard(layout: "26键全键盘拼音", customWords: true)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    var committed = ""
    for (input, expected) in [("hi", "hi"), ("ok", "OK"), ("yes", "yes"), ("sorry", "sorry")] {
      type(input, in: app, nineKey: false)
      let choice = strip.buttons[expected]
      XCTAssertTrue(choice.waitForExistence(timeout: 3), app.debugDescription)
      XCTAssertTrue(choice.isHittable)
      choice.tap()
      committed += expected
      assertInput(committed, in: app)
    }
    type("nihao", in: app, nineKey: false)
    XCTAssertEqual(strip.buttons.matching(NSPredicate(format: "label == %@", "你好")).count, 1,
                   "自定义词与词典中相同的中文候选只能显示一次")
    strip.buttons["你好"].tap()
    committed += "你好"
    assertInput(committed, in: app)
    app.buttons["keyboardLanguageSwitch"].tap()
    type("he", in: app, nineKey: false)
    XCTAssertEqual(strip.buttons.element(boundBy: 0).label, "he")
    app.buttons["keyboardSpace"].tap()
    assertInput(committed + "he ", in: app)
    type("he", in: app, nineKey: false)
    strip.buttons["hello"].tap()
    assertInput(committed + "he hello", in: app)
    XCTAssertFalse(strip.exists)
  }

  func testHongpaiAndPunctuationInNineKeyPinyin() {
    let app = openKeyboard()
    type("4664724", in: app, nineKey: true)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["QAQ"].exists)
    let words = strip.buttons.allElementsBoundByIndex.map(\.label)
    XCTAssertTrue(words.contains("红牌"), "hongpai 应含红牌，实测候选 \(words)")
    strip.buttons["红牌"].tap()
    assertInput("红牌", in: app)
    app.buttons["t9Punctuation"].tap()
    assertInput("红牌，", in: app)
    app.buttons["！"].tap()
    assertInput("红牌！", in: app)
    app.buttons["⌫"].tap()
    assertInput("红牌", in: app)
  }

  func testT9PunctuationSwipeAndMention() {
    let app = openKeyboard()
    let key = app.buttons["t9Punctuation"]
    XCTAssertEqual(key.label, "，。@")
    key.tap()
    let strip = app.scrollViews["keyboardPunctuationScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 4))
    XCTAssertEqual((0..<5).map { strip.buttons.element(boundBy: $0).label }, ["，", "。", "？", "@", "！"])
    let marks = strip.buttons.allElementsBoundByIndex.map(\.label)
    XCTAssertEqual(marks.count, Set(marks).count)
    XCTAssertTrue(Set(marks).isDisjoint(with: [".", "?", "!"]))
    capture("九宫格-快捷标点", in: app)
    strip.buttons["@"].tap()
    assertInput("@", in: app)
    type("64", in: app, nineKey: true)
    app.scrollViews["keyboardCandidateScroll"].buttons["你"].tap()
    assertInput("@你", in: app)
    key.tap()
    strip.swipeLeft()
    assertInput("@你，", in: app)
    let visible = strip.buttons.allElementsBoundByIndex.filter { strip.frame.contains($0.frame) }
    guard !visible.isEmpty else { XCTFail("滑动后没有完整可点的符号"); return }
    let target = visible[visible.count / 2]
    let mark = target.label
    XCTAssertFalse(["，", "。", "？", "@", "！"].contains(mark))
    capture("九宫格-滑动更多符号", in: app)
    target.tap()
    assertInput("@你" + mark, in: app)
  }

  func testCustomStyleIsolationAndCancel() {
    let app = openKeyboard()
    let selector = app.buttons["aiStyleSelector"]
    let custom = app.buttons["aiCustomStyle"]
    let input = app.staticTexts["styleInput"]
    let done = app.buttons["styleDone"]
    app.buttons["keyboardMode.帮你回"].tap()
    selector.tap()
    XCTAssertTrue(custom.waitForExistence(timeout: 4))
    XCTAssertGreaterThanOrEqual(custom.frame.minY, app.buttons["aiSelection.简短"].frame.maxY)
    capture("帮你回-自定义位于预设下方", in: app)
    custom.tap()
    XCTAssertTrue(input.waitForExistence(timeout: 4))
    XCTAssertFalse(done.isEnabled)
    let title = app.staticTexts["styleEditorTitle"]
    let cancel = app.buttons["styleCancel"]
    let layout = app.buttons["keyboardLayoutSwitch"]
    XCTAssertEqual(title.label, "自定义回复风格")
    XCTAssertEqual(title.frame.minX - cancel.frame.maxX, 6, accuracy: 1)
    XCTAssertGreaterThan(layout.frame.minX, title.frame.maxX)
    XCTAssertLessThan(app.frame.maxX - layout.frame.maxX, 16)
    XCTAssertGreaterThan(done.frame.minX, input.frame.maxX)
    XCTAssertEqual(done.frame.midY, input.frame.midY, accuracy: 2)
    type("64", in: app, nineKey: true)
    app.scrollViews["keyboardCandidateScroll"].buttons["你"].tap()
    XCTAssertEqual(input.label, "你│")
    capture("帮你回-自定义编辑", in: app)
    done.tap()
    XCTAssertEqual(selector.label, "回复风格：自定义")
    app.buttons["keyboardMode.超会说"].tap()
    type("64", in: app, nineKey: true)
    app.scrollViews["keyboardCandidateScroll"].buttons["你"].tap()
    selector.tap()
    custom.tap()
    XCTAssertFalse(done.isEnabled)
    app.buttons["keyboardLayoutSwitch"].tap()
    type("nihao", in: app, nineKey: false)
    app.scrollViews["keyboardCandidateScroll"].buttons["你好"].tap()
    XCTAssertEqual(input.label, "你好│")
    XCTAssertEqual(title.label, "自定义话术风格")
    XCTAssertEqual(title.frame.minX - cancel.frame.maxX, 6, accuracy: 1)
    capture("超会说-自定义编辑", in: app)
    done.tap()
    XCTAssertTrue(app.buttons["t9Key.6"].exists)
    XCTAssertEqual(app.staticTexts["keyboardAIDraft"].label, "你│")
    XCTAssertEqual(selector.label, "话术风格：自定义")
    selector.tap()
    custom.tap()
    XCTAssertEqual(input.label, "你好│")
    app.buttons["keyboardEnter"].tap()
    app.buttons["styleCancel"].tap()
    selector.tap()
    custom.tap()
    XCTAssertEqual(input.label, "你好│")
    app.buttons["styleCancel"].tap()
    app.buttons["keyboardMode.帮你回"].tap()
    selector.tap()
    custom.tap()
    XCTAssertEqual(input.label, "你│")
    assertInput("", in: app)
  }

  func testSuperSpeakSubmitSelectedPolishToSendField() {
    let app = openKeyboard(sendTest: true)
    app.buttons["keyboardMode.超会说"].tap()
    XCTAssertEqual(app.buttons["keyboardEnter"].label, "换行")
    type("64", in: app, nineKey: true)
    app.scrollViews["keyboardCandidateScroll"].buttons["你"].tap()
    app.buttons["aiDraftGenerate"].tap()
    let consent = app.buttons["keyboardPromptPrimary"]
    if consent.waitForExistence(timeout: 3) { consent.tap() }
    let choice = app.buttons["aiResult.0"]
    XCTAssertTrue(choice.waitForExistence(timeout: 10), app.debugDescription)
    choice.tap()
    XCTAssertEqual(app.textFields["trialInput"].value as? String, "第一条话术")
    XCTAssertTrue(app.buttons["aiReplySend"].waitForExistence(timeout: 4))
    app.buttons["aiResultClose"].tap()
    XCTAssertEqual(app.buttons["keyboardEnter"].label, "发送")
    capture("超会说-填入后发送", in: app)
    app.buttons["keyboardEnter"].tap()
    XCTAssertTrue(app.staticTexts["trialSubmitted"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.staticTexts["trialSubmitted"].label, "第一条话术")
  }

  func testSuperSpeakEmptyDraftCaretAndLayoutSwitchPreserveDraft() {
    let app = openKeyboard()
    app.buttons["keyboardMode.超会说"].tap()
    let draft = app.staticTexts["keyboardAIDraft"]
    XCTAssertTrue(draft.waitForExistence(timeout: 5))
    draft.tap()
    XCTAssertTrue(draft.label.hasPrefix("│"), "空草稿点击后应显示插入光标")
    let toggle = app.buttons["keyboardLayoutSwitch"]
    XCTAssertTrue(toggle.isHittable)
    toggle.tap()
    XCTAssertTrue(app.otherElements["keyboardTypingKeys"].buttons
      .matching(NSPredicate(format: "label ==[c] %@", "q")).firstMatch.exists)
    type("nihao", in: app, nineKey: false)
    app.scrollViews["keyboardCandidateScroll"].buttons["你好"].tap()
    XCTAssertEqual(draft.label, "你好│")
    toggle.tap()
    XCTAssertTrue(app.buttons["t9Key.6"].exists)
    XCTAssertEqual(draft.label, "你好│", "切换布局应保留草稿")
    type("64", in: app, nineKey: true)
    app.scrollViews["keyboardCandidateScroll"].buttons["你"].tap()
    XCTAssertEqual(draft.label, "你好你│")
    app.buttons["⌫"].tap()
    XCTAssertEqual(draft.label, "你好│")
    assertInput("", in: app)
    capture("超会说-空框光标和九键26键切换", in: app)
  }

  func testSuperSpeakSpellingSitsBelowDraftAndImmediatelyAboveCandidates() {
    for layout in ["九宫格拼音", "26键全键盘拼音"] {
      let nineKey = layout == "九宫格拼音"
      let app = openKeyboard(layout: layout)
      app.buttons["keyboardMode.超会说"].tap()
      type(nineKey ? "64426" : "nihao", in: app, nineKey: nineKey)
      let draft = app.staticTexts["keyboardAIDraft"]
      let spelling = app.scrollViews["keyboardSpellingScroll"]
      XCTAssertTrue(app.buttons["keyboardLayoutSwitch"].isHittable)
      let candidates = app.scrollViews["keyboardCandidateScroll"]
      XCTAssertTrue(spelling.waitForExistence(timeout: 5))
      XCTAssertTrue(candidates.exists)
      XCTAssertLessThan(draft.frame.maxY, spelling.frame.minY)
      XCTAssertLessThanOrEqual(spelling.frame.maxY, candidates.frame.minY)
      XCTAssertLessThan(candidates.frame.minY - spelling.frame.maxY, 15)
      XCTAssertEqual(app.scrollViews.matching(identifier: "keyboardSpellingScroll").count, 1)
      capture("超会说-拼音条紧贴候选-" + (nineKey ? "九键" : "26键"), in: app)
      spelling.buttons["重输"].tap()
      XCTAssertFalse(app.scrollViews["keyboardSpellingScroll"].exists)
      XCTAssertFalse(app.scrollViews["keyboardCandidateScroll"].exists)
      assertInput("", in: app)
      app.terminate()
    }
  }

  func testMultilineDraftEditsDoNotReachTheHost() {
    let app = openKeyboard(layout: "26键全键盘拼音")
    app.buttons["keyboardLanguageSwitch"].tap()
    type("hi", in: app, nineKey: false)
    app.buttons["keyboardSpace"].tap()
    assertInput("hi ", in: app)
    app.buttons["keyboardMode.超会说"].tap()
    let draft = app.staticTexts["keyboardAIDraft"]
    // The half-width of a lowercase j is less than the test tap's rounding
    // margin. A wide first glyph locates the start of a line unambiguously.
    for text in ["abc", "def", "ghi", "wkl"] {
      type(text, in: app, nineKey: false)
      app.buttons["keyboardEnter"].tap()
    }
    type("mno", in: app, nineKey: false)
    XCTAssertEqual(draft.label, "abc\ndef\nghi\nwkl\nmno│")
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "超会说-多行草稿末尾"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    draft.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.50)).tap()
    type("x", in: app, nineKey: false)
    XCTAssertEqual(draft.label, "abc\ndef\nghi\nx│wkl\nmno")
    app.buttons["⌫"].tap()
    XCTAssertEqual(draft.label, "abc\ndef\nghi\n│wkl\nmno")
    app.buttons["keyboardMode.键盘"].tap()
    assertInput("hi ", in: app)
  }

  func testSuperSpeakSystemPasteAndLongPressMenu() {
    let app = openKeyboard(clipboard: "明天见！")
    app.buttons["keyboardMode.超会说"].tap()
    let draft = app.staticTexts["keyboardAIDraft"]
    app.buttons["keyboardPasteOrSpelling"].tap()
    XCTAssertEqual(draft.label, "明天见！│")
    draft.coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.18)).tap()
    XCTAssertEqual(draft.label, "│明天见！")
    draft.press(forDuration: 0.9)
    capture("超会说-长按粘贴", in: app)
    let menu = app.menuItems["粘贴"]
    if menu.waitForExistence(timeout: 2) { menu.tap() }
    else {
      let button = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "粘贴", "keyboardPasteOrSpelling")).firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 4), app.debugDescription)
      button.tap()
    }
    XCTAssertEqual(draft.label, "明天见！│明天见！")
    assertInput("", in: app)
  }

  func testPasteDuringCompositionAndInLocalDraft() {
    let sample = "明天见！"
    let app = openKeyboard(clipboard: sample)
    let paste = app.buttons["keyboardPasteOrSpelling"]
    paste.tap()
    assertInput(sample, in: app)
    type("64", in: app, nineKey: true)
    let first = app.scrollViews["keyboardCandidateScroll"].buttons.element(boundBy: 0).label
    XCTAssertFalse(first.isEmpty)
    paste.tap()
    assertInput(sample + first + sample, in: app)
    app.buttons["keyboardMode.超会说"].tap()
    paste.tap()
    XCTAssertEqual(app.staticTexts["keyboardAIDraft"].label, sample + "│")
    app.buttons["keyboardMode.键盘"].tap()
    assertInput(sample + first + sample, in: app)
  }

  func testSessionLayoutAndLanguageSwitchesCommitOnceAndReturnFromEnglishSymbols() {
    let app = openKeyboard()
    capture("九键-切换入口", in: app)
    app.buttons["keyboardLayoutSwitch"].tap()
    XCTAssertFalse(app.buttons["t9Key.6"].exists)
    XCTAssertEqual(app.buttons["keyboardLanguageSwitch"].label, "切换到英文")
    capture("26键-中文和快捷标点", in: app)
    type("nihao", in: app, nineKey: false)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let chinese = strip.buttons.element(boundBy: 0).label
    XCTAssertFalse(chinese.isEmpty)
    app.buttons["keyboardLanguageSwitch"].tap()
    assertInput(chinese, in: app)
    XCTAssertFalse(strip.exists, "切英文后旧拼音候选必须消失")
    type("hey", in: app, nineKey: false)
    app.buttons["符"].tap()
    assertInput(chinese + "hey", in: app)
    XCTAssertFalse(strip.exists)
    XCTAssertTrue(app.buttons["keyboardSymbolsReturn"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["!"].exists, "英文应默认打开英文符号页")
    capture("英文符号-返回原布局", in: app)
    app.buttons["!"].tap()
    assertInput(chinese + "hey!", in: app)
    app.buttons["keyboardSpace"].tap()
    assertInput(chinese + "hey! ", in: app)
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists, "空格应收起符号页")
    XCTAssertFalse(app.buttons["!"].exists)
    XCTAssertEqual(app.buttons["keyboardLanguageSwitch"].label, "切换到拼音")
    capture("英文-空格返回键盘", in: app)
    type("go", in: app, nineKey: false)
    app.buttons["keyboardLanguageSwitch"].tap()
    assertInput(chinese + "hey! go", in: app)
    XCTAssertFalse(strip.exists)
    app.buttons["keyboardLayoutSwitch"].tap()
    XCTAssertTrue(app.buttons["t9Key.6"].waitForExistence(timeout: 3))
    assertInput(chinese + "hey! go", in: app)
  }

  func testChineseSymbolsReturnToFullPinyinByButtonAndSpace() {
    let app = openKeyboard(layout: "26键全键盘拼音")
    type("nihao", in: app, nineKey: false)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let chinese = strip.buttons.element(boundBy: 0).label
    XCTAssertFalse(chinese.isEmpty)
    app.buttons["符"].tap()
    assertInput(chinese, in: app)
    XCTAssertFalse(strip.exists)
    XCTAssertTrue(app.buttons["！"].waitForExistence(timeout: 3), "拼音应默认打开中文符号页")
    app.buttons["！"].tap()
    assertInput(chinese + "！", in: app)
    app.buttons["keyboardSymbolsReturn"].tap()
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists)
    XCTAssertFalse(app.buttons["！"].exists)
    XCTAssertFalse(app.buttons["t9Key.6"].exists, "显式返回应保留26键拼音布局")
    XCTAssertEqual(app.buttons["keyboardLanguageSwitch"].label, "切换到英文")
    type("hao", in: app, nineKey: false)
    XCTAssertTrue(strip.buttons["好"].waitForExistence(timeout: 3))
    strip.buttons["好"].tap()
    assertInput(chinese + "！好", in: app)
    app.buttons["符"].tap()
    app.buttons["，"].tap()
    app.buttons["keyboardSpace"].tap()
    assertInput(chinese + "！好， ", in: app)
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists)
    XCTAssertFalse(app.buttons["！"].exists)
    XCTAssertEqual(app.buttons["keyboardQuickPunctuation"].label, "，")
    XCTAssertEqual(app.buttons["keyboardLanguageSwitch"].label, "切换到英文")
    type("ma", in: app, nineKey: false)
    XCTAssertTrue(strip.buttons["吗"].waitForExistence(timeout: 3))
    strip.buttons["吗"].tap()
    assertInput(chinese + "！好， 吗", in: app)
  }

  func testQuickPunctuationAcceptsChineseAndLiteralEnglishWithoutChangingLayout() {
    let app = openKeyboard(layout: "26键全键盘拼音", customWords: true)
    let mark = app.buttons["keyboardQuickPunctuation"]
    type("nihao", in: app, nineKey: false)
    XCTAssertEqual(mark.label, "，")
    mark.tap()
    assertInput("你好，", in: app)
    XCTAssertFalse(app.scrollViews["keyboardCandidateScroll"].exists)
    app.buttons["keyboardLanguageSwitch"].tap()
    XCTAssertEqual(mark.label, ".")
    type("he", in: app, nineKey: false)
    mark.tap()
    assertInput("你好，he.", in: app)
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists)
    type("ok", in: app, nineKey: false)
    app.buttons["keyboardSpace"].tap()
    assertInput("你好，he.ok ", in: app)
  }

  func testNumberSymbolsAndKaomojiReturnWithoutOldPanelsOrShiftState() {
    let app = openKeyboard()
    type("64", in: app, nineKey: true)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    XCTAssertTrue(strip.waitForExistence(timeout: 3))
    let chinese = strip.buttons.element(boundBy: 0).label
    XCTAssertFalse(chinese.isEmpty)
    app.buttons["123"].tap()
    assertInput(chinese, in: app)
    XCTAssertFalse(strip.exists)
    app.buttons["7"].tap()
    app.buttons["#@¥"].tap()
    app.buttons["#"].tap()
    assertInput(chinese + "7#", in: app)
    app.buttons["keyboardSymbolsReturn"].tap()
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists)
    XCTAssertFalse(app.buttons["#"].exists)
    XCTAssertTrue(app.buttons["#@¥"].exists, "数字来源的符号页应先返回数字面板")
    XCTAssertFalse(app.buttons["t9Key.6"].exists)
    app.buttons["8"].tap()
    app.buttons["拼音"].tap()
    assertInput(chinese + "7#8", in: app)
    XCTAssertTrue(app.buttons["t9Key.6"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["#@¥"].exists)
    app.buttons["^_^"].tap()
    XCTAssertTrue(app.buttons["QAQ"].waitForExistence(timeout: 3))
    app.buttons["keyboardLanguageSwitch"].tap()
    XCTAssertFalse(app.buttons["QAQ"].exists)
    app.buttons["keyboardShift"].tap()
    XCTAssertEqual(app.buttons["keyboardShift"].value as? String, "大写")
    app.buttons["keyboardLanguageSwitch"].tap()
    XCTAssertTrue(app.buttons["t9Key.6"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["QAQ"].exists, "切回九键不能恢复旧颜文字面板")
    XCTAssertFalse(app.buttons["keyboardSymbolsReturn"].exists)
    assertInput(chinese + "7#8", in: app)
    app.buttons["keyboardLanguageSwitch"].tap()
    type("hi", in: app, nineKey: false)
    app.buttons["keyboardSpace"].tap()
    assertInput(chinese + "7#8hi ", in: app)
  }

  func testRepeatedTypingHasNoFooterGapAndKeepsGridAnchored() {
    let app = openKeyboard()
    let content = app.otherElements["keyboardContent"]
    let keys = app.otherElements["keyboardTypingKeys"]
    XCTAssertTrue(content.exists && keys.exists, app.debugDescription)
    XCTAssertLessThanOrEqual(abs(content.frame.maxY - keys.frame.maxY), 1, "按键下方不应再有光标滑块或占位条")
    let space = app.buttons["keyboardSpace"].frame
    let rounds = 8
    for count in 1...rounds {
      for name in ["t9Key.6", "t9Key.4", "t9Key.4", "t9Key.2", "t9Key.6"] { app.buttons[name].tap() }
      let nihao = app.buttons["你好"]
      XCTAssertTrue(nihao.waitForExistence(timeout: 3), app.debugDescription)
      if count == 1 {
        let beforeSwipe = app.textViews["trialInput"].value as? String
        let candidates = app.scrollViews["keyboardCandidateScroll"]
        XCTAssertFalse(app.buttons["QAQ"].exists, "普通拼音输入不应展开颜文字")
        XCTAssertTrue(app.buttons["ni"].exists, "缺少可选拼音")
        XCTAssertLessThanOrEqual(app.buttons["重输"].frame.maxY, candidates.frame.minY,
                                 "可选拼音应在最终候选上方")
        XCTAssertLessThanOrEqual(candidates.frame.maxY, keys.frame.minY)
        candidates.swipeLeft(); candidates.swipeRight()
        XCTAssertEqual(app.textViews["trialInput"].value as? String, beforeSwipe, "滑动候选不得提前提交")
        // Start a fresh composition before the commit check. Candidate scroll
        // deceleration differs on simulator/device; cancellation is verified
        // above without depending on the exact final horizontal offset.
        for _ in 0..<5 { app.buttons["⌫"].tap() }
        XCTAssertFalse(candidates.exists)
        XCTAssertEqual(app.textViews["trialInput"].value as? String ?? "", "", "删完拼音不能留下残字")
        for name in ["t9Key.6", "t9Key.4", "t9Key.4", "t9Key.2", "t9Key.6"] { app.buttons[name].tap() }
        XCTAssertTrue(nihao.waitForExistence(timeout: 3))
      }
      nihao.tap()
      let expected = String(repeating: "你好", count: count)
      let inserted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: app.textViews["trialInput"])
      let result = XCTWaiter.wait(for: [inserted], timeout: 5)
      if result != .completed {
        let failure = XCTAttachment(screenshot: app.screenshot()); failure.name = "连续输入-上屏失败"; failure.lifetime = .keepAlways; add(failure)
      }
      XCTAssertEqual(result, .completed, app.debugDescription)
      XCTAssertLessThanOrEqual(abs(content.frame.maxY - keys.frame.maxY), 1)
      XCTAssertEqual(app.buttons["keyboardSpace"].frame.maxY, space.maxY, accuracy: 1)
    }
    if app.buttons["×"].exists { app.buttons["×"].tap() }
    app.buttons["keyboardLanguageSwitch"].tap()
    for letter in ["h", "e", "l", "l", "o"] {
      keys.buttons.matching(NSPredicate(format: "label ==[c] %@", letter)).firstMatch.tap()
    }
    let delete = app.buttons.matching(NSPredicate(format: "label == %@", "⌫")).firstMatch
    delete.tap()
    assertInput(String(repeating: "你好", count: rounds) + "hell", in: app)
    keys.buttons.matching(NSPredicate(format: "label ==[c] %@", "o")).firstMatch.tap()
    app.buttons["keyboardSpace"].tap()
    let english = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value == %@", String(repeating: "你好", count: rounds) + "hello "),
      object: app.textViews["trialInput"])
    XCTAssertEqual(XCTWaiter.wait(for: [english], timeout: 5), .completed, app.debugDescription)
    // Keep a single long preedit wider than the candidate viewport, then undo
    // one key. The host and the scrollable candidate must contain the same word.
    let longWord = String(repeating: "wm", count: 18)
    let prefix = String(repeating: "你好", count: rounds) + "hello "
    for letter in longWord {
      keys.buttons.matching(NSPredicate(format: "label ==[c] %@", String(letter))).firstMatch.tap()
    }
    assertInput(prefix + longWord, in: app)
    let strip = app.scrollViews["keyboardCandidateScroll"]
    let word = strip.buttons[longWord]
    XCTAssertTrue(word.waitForExistence(timeout: 3))
    XCTAssertGreaterThan(word.frame.width, strip.frame.width, "长候选应可横滑查看全文")
    XCTAssertEqual(word.frame.maxX, strip.frame.maxX, accuracy: 2, "连续输入长英文应跟随原文末尾")
    capture("长英文-原文跟随末尾", in: app)
    let initialX = word.frame.minX
    strip.swipeRight()
    XCTAssertGreaterThan(word.frame.minX, initialX, "仍须允许手动向右滑回开头")
    assertInput(prefix + longWord, in: app)
    keys.buttons.matching(NSPredicate(format: "label ==[c] %@", "x")).firstMatch.tap()
    let extended = strip.buttons[longWord + "x"]
    XCTAssertTrue(extended.waitForExistence(timeout: 3))
    XCTAssertEqual(extended.frame.maxX, strip.frame.maxX, accuracy: 2, "继续打字应重新跟随末尾")
    assertInput(prefix + longWord + "x", in: app)
    strip.swipeRight()
    delete.tap()
    assertInput(prefix + longWord, in: app)
    XCTAssertEqual(word.frame.maxX, strip.frame.maxX, accuracy: 2, "回删应重新跟随当前原文末尾")
    for _ in 0..<(longWord.count - 2) { delete.tap() }
    assertInput(prefix + String(longWord.prefix(2)), in: app)
    let short = strip.buttons[String(longWord.prefix(2))]
    XCTAssertEqual(short.frame.minX, strip.frame.minX, accuracy: 2, "原文变短后应回到开头")
    app.buttons["keyboardLanguageSwitch"].tap()
    XCTAssertTrue(app.buttons["t9Key.6"].exists)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "连续输入-移除底部占位条"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }
}
