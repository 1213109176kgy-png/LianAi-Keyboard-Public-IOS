import Foundation
import LianAiCore

@MainActor
enum InputLexicon {
  private(set) static var predictionBase: PredictionIndex?
  private(set) static var predictionEnhanced: PredictionIndex?
  private static var predictionLoad: Task<Void, Never>?
  // Building the two indexes scans almost 195k contexts. Publish the immutable
  // pair together, and never make the first keystroke or selection wait for it.
  @discardableResult
  static func preparePredictions() -> Task<Void, Never> {
    if let predictionLoad { return predictionLoad }
    let loading = Task.detached(priority: .utility) {
      (loadPrediction("prediction-base"), loadPrediction("prediction-enhanced"))
    }
    let publish = Task { @MainActor in
      (predictionBase, predictionEnhanced) = await loading.value
    }
    predictionLoad = publish
    return publish
  }
  nonisolated private static func loadPrediction(_ name: String) -> PredictionIndex? {
    guard let url = Bundle.main.url(forResource: name, withExtension: "bin", subdirectory: "InputData"),
      let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
    return try? PredictionIndex(data: data)
  }

  nonisolated static let readings: [Unicode.Scalar: [String]] = {
    guard
      let url = Bundle.main.url(
        forResource: "pinyin", withExtension: "txt", subdirectory: "InputData"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [:] }
    var result: [Unicode.Scalar: [String]] = [:]
    result.reserveCapacity(45_000)
    // Many thousands of characters share the same ~1,550 toned syllables.
    // Normalize each spelling once, not on every occurrence in the dictionary.
    var syllables: [Substring: String] = [:]
    let locale = Locale(identifier: "en_US")
    for line in text.split(whereSeparator: \.isNewline) where line.hasPrefix("U+") {
      guard let colon = line.firstIndex(of: ":"),
        let value = UInt32(line[..<colon].dropFirst(2), radix: 16),
        let scalar = Unicode.Scalar(value)
      else { continue }
      let spellings = line[line.index(after: colon)...].prefix { $0 != "#" }
      result[scalar] = spellings.split(separator: ",").compactMap { item in
        let spelling = item.drop(while: \.isWhitespace).prefix { !$0.isWhitespace }
        if let cached = syllables[spelling] { return cached }
        let normalized = spelling.folding(options: .diacriticInsensitive, locale: locale)
          .lowercased().filter { $0.isASCII && $0.isLetter }
        guard !normalized.isEmpty else { return nil }
        syllables[spelling] = normalized
        return normalized
      }
    }
    return result
  }()
  nonisolated static let english: [String] = {
    guard
      let url = Bundle.main.url(
        forResource: "en.dict", withExtension: "yaml", subdirectory: "InputData"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return text.split(whereSeparator: \.isNewline).compactMap { line in
      guard !line.hasPrefix("#"), line.contains("\t"), let word = line.split(separator: "\t").first,
        word.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "'" || $0 == "-") })
      else { return nil }
      return String(word)
    }
  }()
  private struct ReadingKey: Hashable { let text: String; let digits: String }
  private static var readingCache: [ReadingKey: String] = [:]
  private static var codeCache: [String: String] = [:]
  private static var readingPreparation: Task<Void, Never>?
  static func prepareChineseReadings() {
    guard readingPreparation == nil else { return }
    readingPreparation = Task.detached(priority: .userInitiated) { _ = readings }
  }
  private static var englishPreparation: Task<Void, Never>?
  static func prepareEnglishCompletions() {
    guard englishPreparation == nil else { return }
    englishPreparation = Task.detached(priority: .userInitiated) { _ = englishIndex }
  }
  static func code(_ value: String) -> String {
    if let cached = codeCache[value] { return cached }
    let groups = ["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"]
    let result = value.lowercased().compactMap { letter in
      groups.firstIndex { $0.contains(letter) }.map { String($0 + 2) }
    }.joined()
    if codeCache.count >= 2048 { codeCache.removeAll(keepingCapacity: true) }
    codeCache[value] = result
    return result
  }
  static func reading(_ text: String, digits: String) -> String {
    let key = ReadingKey(text: text, digits: digits)
    if let cached = readingCache[key] { return cached }
    var remaining = digits
    let numeric = digits.allSatisfy(\.isNumber)
    let result = text.unicodeScalars.compactMap { scalar -> String? in
      guard let variants = readings[scalar], !variants.isEmpty else { return nil }
      let reading =
        variants.first {
          let code = numeric ? code($0) : $0
          return remaining.hasPrefix(code) || code.hasPrefix(remaining)
        } ?? variants[0]
      remaining = String(remaining.dropFirst(min(remaining.count, (numeric ? code(reading) : reading).count)))
      return reading
    }.joined(separator: " ")
    if readingCache.count >= 4096 { readingCache.removeAll(keepingCapacity: true) }
    readingCache[key] = result
    return result
  }
  // The bundled T9 schema accepts full syllables only. Offer matching initials
  // when the engine has no word at all, without disturbing its ranked results.
  private static let chatInitials: [String: [String]] = {
    let phrases = [
      "你好", "在吗", "早安", "晚安", "早上好", "晚上好", "今天", "明天", "昨天",
      "哈哈", "很好", "还好", "刚好", "哥哥", "嘿嘿", "好啊", "好的", "可以", "可以啊",
      "谢谢", "谢谢你", "没事", "没关系", "没问题", "知道了", "收到", "辛苦了", "加油",
      "吃饭", "吃了吗", "吃饭了吗", "下班", "回家", "到家了", "在路上", "等一下", "等我",
      "马上到", "一会见", "明天见", "去哪儿", "怎么办", "为什么", "真的吗", "有空吗",
      "想你", "想你了", "喜欢你", "我也是", "我爱你", "早点睡", "好好休息", "注意安全",
      "帮你买了", "帮你看看", "给你看看", "给你发了", "不用了", "不客气", "不好意思",
    ]
    return Dictionary(grouping: phrases) { phrase in
      let initials = phrase.unicodeScalars.compactMap { readings[$0]?.first?.first }
      return code(String(initials))
    }
  }()
  static func abbreviatedChinese(_ digits: String) -> [String] {
    guard (2...4).contains(digits.count) else { return [] }
    return chatInitials[digits] ?? []
  }
  static let common = [
    "the", "be", "to", "of", "and", "a", "in", "that", "have", "i", "it", "for", "not", "on",
    "with", "he", "as", "you", "do", "at", "this", "is", "hello", "please", "thanks", "thank", "we",
    "will", "can", "could", "should", "would", "project", "meeting", "message", "today", "tomorrow",
  ]
  nonisolated static let phrases = [
    "thank you", "please let me know", "let me know", "as soon as possible", "for your reference",
    "best regards", "good morning", "good afternoon", "happy to help", "sounds good",
    "see you soon", "talk to you later",
  ]
  private struct EnglishIndex: Sendable {
    let words: [String]
    let prefixes: [String: [Int]]
    let lengths: [Int: [Int]]
  }
  nonisolated private static let englishIndex: EnglishIndex = {
    let words = english + phrases
    var prefixes: [String: [Int]] = [:], lengths: [Int: [Int]] = [:]
    for (index, word) in words.enumerated() {
      let lower = word.lowercased()
      for size in 1...min(2, lower.count) { prefixes[String(lower.prefix(size)), default: []].append(index) }
      lengths[lower.count, default: []].append(index)
    }
    return EnglishIndex(words: words, prefixes: prefixes, lengths: lengths)
  }()
  private static let commonScores = Dictionary(uniqueKeysWithValues: common.enumerated().map { ($0.element, 50000 - $0.offset * 500) })
  static func completions(_ prefix: String, custom: [String], learned: [String: Int] = [:])
    -> [String]
  {
    let query = prefix.lowercased()
    var scores: [String: Double] = [:]
    func score(_ word: String) -> Double {
      if let value = scores[word] { return value }
      let lower = word.lowercased()
      let value = Double(learned[lower] ?? 0) * 100000 + Double(commonScores[lower] ?? 0) - Double(word.count) * 0.05
      scores[word] = value
      return value
    }
    func sorted(_ values: [String]) -> [String] {
      values.sorted {
        score($0) == score($1)
          ? ($0.count == $1.count ? $0 < $1 : $0.count < $1.count) : score($0) > score($1)
      }
    }
    let index = englishIndex
    let indexPrefix = String(query.prefix(2))
    let positions = query.isEmpty ? Array(index.words.indices) : index.prefixes[indexPrefix] ?? []
    let matches = Array(sorted(positions.map { index.words[$0] }.filter { $0.lowercased().hasPrefix(query) }).prefix(15))
    let corrected: [String]
    if matches.isEmpty && query.count >= 3 {
      let nearby = ((query.count - 1)...(query.count + 1)).flatMap { index.lengths[$0] ?? [] }
      corrected = Array(sorted(nearby.map { index.words[$0] }.filter { oneEdit(query, $0.lowercased()) }).prefix(6))
    } else { corrected = [] }
    let customMatches = custom.filter { $0.lowercased().hasPrefix(query) }
    // Space/return commit the first choice. Keep the exact typed text there,
    // even when a custom word or a learned completion ranks above it.
    var seen: Set<String> = [query]
    let suggestions = (customMatches + matches + corrected).filter {
      seen.insert($0.lowercased()).inserted
    }.map { word in
      prefix == prefix.uppercased()
        ? word.uppercased()
        : prefix.first?.isUppercase == true ? word.prefix(1).uppercased() + word.dropFirst() : word
    }
    return [prefix] + suggestions
  }
  private static func oneEdit(_ left: String, _ right: String) -> Bool {
    let a = Array(left)
    let b = Array(right)
    guard abs(a.count - b.count) <= 1 else { return false }
    var i = 0
    var j = 0
    var changes = 0
    while i < a.count && j < b.count {
      if a[i] == b[j] {
        i += 1
        j += 1
        continue
      }
      changes += 1
      if changes > 1 { return false }
      if a.count > b.count {
        i += 1
      } else if b.count > a.count {
        j += 1
      } else {
        i += 1
        j += 1
      }
    }
    return changes + (i < a.count || j < b.count ? 1 : 0) <= 1
  }
}
