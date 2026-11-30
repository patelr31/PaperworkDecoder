import Foundation
import FoundationModels

// MARK: - Medical documents: on-device only
//
// Medical text (lab reports, discharge instructions, prescription labels) is processed only by
// Apple's on-device model. There is no cloud fallback for this mode: if the phone cannot run the
// model, the app says so instead of sending health information anywhere.
//
// The model explains; it is never trusted for safety-critical facts:
//  • lab high/low flags are recomputed from the reference range printed on the document,
//  • medicine instructions must appear in the document word for word (otherwise the original
//    line is shown), and
//  • dates must appear in the document.

@Generable
enum LabFlag: String, Sendable {
  case low, normal, high, unknown
}

@Generable
struct LabItem: Sendable {
  var name: String
  var value: String
  var referenceRange: String
  var flag: LabFlag
  @Guide(description: "What this test measures, one short plain sentence. Do not diagnose.")
  var meaning: String
}

@Generable
struct MedicineItem: Sendable {
  var name: String
  var dose: String
  @Guide(description: "When and how to take it, copied word for word from the document")
  var howToTake: String
}

@Generable
struct MedicalDecoded: Sendable {
  @Guide(description: "Kind of medical document, 2-5 plain words")
  var documentType: String
  @Guide(description: "Clinic, hospital, lab or pharmacy that issued it")
  var issuer: String
  @Guide(description: "What this document is about, in 1-2 short plain sentences. Do not restate doses.")
  var plainSummary: String
  @Guide(description: "Test results listed in the document, if any", .maximumCount(20))
  var results: [LabItem]
  @Guide(description: "Medicines listed in the document, if any", .maximumCount(10))
  var medications: [MedicineItem]
  @Guide(description: "Appointments, tests or dates to remember, copied exactly", .maximumCount(5))
  var dates: [String]
  @Guide(description: "Questions the reader could ask their doctor", .count(2...3))
  var questionsForDoctor: [String]
  @Guide(description: "Money the patient may owe, copied exactly from the document. Empty string if none.")
  var amountYouMayOwe: String
}

/// A lab line after the app has checked it against the document's own reference range.
struct CheckedLab: Sendable, Hashable {
  var name: String
  var value: String
  var range: String
  var flag: LabFlag
  var meaning: String
  /// True when the flag was computed from the printed range (or the document's own H/L marker).
  var verified: Bool
}

struct CheckedMedicine: Sendable, Hashable {
  var name: String
  var dose: String
  var instructions: String
  /// False when the model's wording wasn't found in the document and the original line is shown.
  var copiedFromDocument: Bool
  var stop: Bool
}

struct MedicalResult: Sendable {
  var documentType: String
  var issuer: String
  var summary: String
  var labs: [CheckedLab]
  var medicines: [CheckedMedicine]
  var dates: [String]
  var questions: [String]
  var amountYouMayOwe: String = ""
  var millis: Int
  var corrections: Int   // how many model claims the app corrected against the document
  var fromPhoto = false
  var hiddenPhotoLabs = 0
}

enum MedicalError: LocalizedError {
  case onDeviceUnavailable(String)
  case declined
  case tooLong
  case couldNotRead

  var errorDescription: String? {
    switch self {
    case .onDeviceUnavailable(let why):
      return "Medical documents are only read on this iPhone, never in the cloud. \(why), so this document can't be explained here."
    case .declined:
      return "Apple's on-device model declined this document. Nothing was sent anywhere. Try a photo of just one page."
    case .tooLong:
      return "This document is too long to read on the phone. Try one page at a time. Nothing was sent anywhere."
    case .couldNotRead:
      return "The on-device model couldn't read this document. Nothing was sent anywhere. Try a clearer photo of one page."
    }
  }
}

@MainActor
final class MedicalDecoder {
  static let characterBudget = 7_000

  private let instructions =
    "You help people understand their own medical paperwork. Explain in plain English. Copy numbers, names of medicines and dates exactly. Do not diagnose."

  /// Permissive transformations suit this task: the user supplies the text and asks for an explanation.
  private var model: SystemLanguageModel { SystemLanguageModel(guardrails: .permissiveContentTransformations) }

  func decode(_ text: String, statusIfUnavailable: String, fromPhoto: Bool = false) async throws -> MedicalResult {
    var result = try await decodeText(text, statusIfUnavailable: statusIfUnavailable)
    result.fromPhoto = fromPhoto
    if fromPhoto {
      // A photo's table layout can scramble which number belongs to which test. Show only rows the app
      // could read as a complete "test  value  range" line; never the model's guesses.
      let before = result.labs.count
      result.labs = result.labs.filter { $0.verified }
      result.hiddenPhotoLabs = before - result.labs.count
    }
    return result
  }

  private func decodeText(_ text: String, statusIfUnavailable: String) async throws -> MedicalResult {
    guard SystemLanguageModel.default.isAvailable else { throw MedicalError.onDeviceUnavailable(statusIfUnavailable) }
    guard text.count <= Self.characterBudget else { throw MedicalError.tooLong }
    let start = Date()
    let decoded: MedicalDecoded
    do {
      let session = LanguageModelSession(model: model, instructions: instructions)
      decoded = try await session.respond(to: "Write every field in English.\nDocument:\n\(text)",
                                          generating: MedicalDecoded.self).content
    } catch {
      let described = String(describing: error).lowercased()
      appLog.error("Medical decode failed: \(String(describing: type(of: error)), privacy: .public)")
      if described.contains("contextwindow") || described.contains("context window") { throw MedicalError.tooLong }
      // Guardrail declines (LanguageModelSession.GenerationError or iOS 27's LanguageModelError) and other
      // structured-output failures: fall back to a short plain-language explanation, still on-device.
      return try await plainFallback(text, start: start)
    }
    return MedicalVerifier.verify(decoded, against: text,
                                  millis: Int(Date().timeIntervalSince(start) * 1000))
  }

  private func plainFallback(_ text: String, start: Date) async throws -> MedicalResult {
    do {
      let session = LanguageModelSession(model: model, instructions: instructions)
      let summary = try await session.respond(
        to: "In 2 or 3 short plain English sentences, say what kind of document this is and what it says. Do not diagnose.\nDocument:\n\(text)"
      ).content
      let labs = LabRangeParser.parse(text).map {
        CheckedLab(name: $0.name, value: $0.value, range: $0.range, flag: $0.flag, meaning: "", verified: true)
      }
      return MedicalResult(documentType: "Medical document", issuer: "", summary: summary, labs: labs,
                           medicines: MedicalVerifier.stopLines(in: text) + (text.range(of: #"(?i)\b\d+(\.\d+)?\s?(mg|mcg|tablet|capsule)s?\b"#, options: .regularExpression) != nil
                             ? [CheckedMedicine(name: "Medicines", dose: "", instructions: "See your document for the full list",
                                                copiedFromDocument: false, stop: false)] : []), dates: [],
                           questions: ["What does this document mean for me?", "Is there anything I need to do next?"],
                           millis: Int(Date().timeIntervalSince(start) * 1000), corrections: 0)
    } catch {
      throw MedicalError.declined
    }
  }
}

// MARK: - Deterministic checks against the source document

enum MedicalVerifier {
  static func verify(_ d: MedicalDecoded, against source: String, millis: Int) -> MedicalResult {
    var corrections = 0
    let parsed = LabRangeParser.parse(source)

    // Labs: match the model's row to exactly one parsed row (by name, then by value, so translated
    // names still match); flags always come from the document.
    var labs: [CheckedLab] = []
    var usedParsed = Set<Int>()
    for item in d.results {
      let key = normalize(item.name)
      guard !key.isEmpty else { corrections += 1; continue }
      let free = parsed.indices.filter { !usedParsed.contains($0) }
      let exact = free.filter { normalize(parsed[$0].name) == key }
      let prefix = free.filter {
        let n = normalize(parsed[$0].name)
        return (n.hasPrefix(key) || key.hasPrefix(n)) && abs(n.count - key.count) <= 3
      }
      let itemNum = firstNumber(item.value)
      let byValue = free.filter { itemNum != nil && firstNumber(parsed[$0].value) == itemNum }
      let byName = exact.first ?? (prefix.count == 1 ? prefix.first : nil)
      let pick = byName ?? (byValue.count == 1 ? byValue.first : nil)
      if let i = pick {
        usedParsed.insert(i)
        let p = parsed[i]
        if p.flag != item.flag { corrections += 1 }
        // A value-only match (e.g. a translated name) keeps the document's name but not the AI's explanation.
        labs.append(CheckedLab(name: p.name, value: p.value, range: p.range, flag: p.flag,
                               meaning: byName != nil ? item.meaning : "", verified: true))
      } else if parsed.contains(where: { firstNumber($0.value) == itemNum && itemNum != nil }) {
        continue   // already shown from the document's own row
      } else if looksLikeLabValue(item, in: source) {
        // Present in the document but not parseable: show it without a flag or an AI-made range.
        let rangeInDoc = !item.referenceRange.isEmpty && containsLoosely(source, item.referenceRange)
        labs.append(CheckedLab(name: item.name, value: item.value, range: rangeInDoc ? item.referenceRange : "",
                               flag: .unknown, meaning: item.meaning, verified: false))
        if item.flag != .unknown { corrections += 1 }
      } else {
        corrections += 1   // not a real result in the document: drop it
      }
    }
    // Results the model skipped but the document clearly lists.
    for (i, p) in parsed.enumerated() where !usedParsed.contains(i) {
      labs.append(CheckedLab(name: p.name, value: p.value, range: p.range, flag: p.flag, meaning: "", verified: true))
    }
    var seenLabs = Set<String>()
    labs = labs.filter { seenLabs.insert(normalize($0.name) + "|" + normalize($0.value)).inserted }

    // Medicines: instructions come from the medicine's own line(s) in the document.
    var medicines: [CheckedMedicine] = []
    let lines = source.components(separatedBy: .newlines)
    let stopSection = stopSectionLines(lines)
    var usedLines = Set<Int>()
    for m in d.medications {
      let firstWord = m.name.split(separator: " ").first.map(String.init) ?? m.name
      guard firstWord.count > 2,
            let (start, block) = drugBlock(for: firstWord, fullName: m.name, dose: m.dose + " " + m.name, in: lines, excluding: usedLines)
      else { corrections += 1; continue }
      usedLines.insert(start)
      let name = containsLoosely(source, m.name) ? m.name : firstWord
      let stop = isStopInstruction(lines[start]) || stopSection.contains(start)
      let instructions: String
      let copied: Bool
      if !m.howToTake.isEmpty, containsLoosely(block, m.howToTake), m.howToTake.count >= block.count / 2 {
        instructions = m.howToTake; copied = true
      } else {
        instructions = block; copied = false   // the document's own words, never a paraphrase
        if !containsLoosely(block, m.howToTake) { corrections += 1 }
      }
      medicines.append(CheckedMedicine(name: name, dose: m.dose, instructions: instructions,
                                       copiedFromDocument: copied, stop: stop))
    }
    // STOP lines are safety-critical: add any the model left out.
    for (i, line) in lines.enumerated() where (isStopInstruction(line) || stopSection.contains(i)) && !usedLines.contains(i)
      && !line.trimmingCharacters(in: .whitespaces).hasSuffix(":") && (stopSection.contains(i) || mentionsMedicine(line)) {
      let cleaned = line.trimmingCharacters(in: CharacterSet(charactersIn: " -•*\t"))
      let name = cleaned.replacingOccurrences(of: #"^(?i)(stop|discontinue)\s*:?\s*"#, with: "", options: .regularExpression)
      let words = name.split(separator: " ").prefix(4).joined(separator: " ")
      medicines.append(CheckedMedicine(name: words.isEmpty ? "Medicine" : words, dose: "",
                                       instructions: stopSection.contains(i) ? "Listed under a STOP heading: \(cleaned)" : cleaned,
                                       copiedFromDocument: false, stop: true))
      corrections += 1
    }

    // Keep only dates printed in the document, and never the patient's date of birth.
    let birthDates = birthDateStrings(in: source)
    var dates: [String] = []
    for date in d.dates {
      guard let key = datePart(date) ?? monthDate(date) else { corrections += 1; continue }
      let isBirth = birthDates.contains { key.contains($0) || $0.contains(key) }
      // Show the document's own words around the date (e.g. "Discharge: 11/26/2026"), so the event
      // can't be mixed up, and never a segment holding the date of birth or the patient's name.
      guard !isBirth, let line = lines.first(where: { containsLoosely($0, key) }) else { corrections += 1; continue }
      let segments = line.components(separatedBy: "  ").flatMap {
        $0.replacingOccurrences(of: #"(?<!\b(?:Dr|Mr|Mrs|Ms|St|Sr|Jr|Dra))\. "#, with: "\u{1F}", options: .regularExpression)
          .components(separatedBy: "\u{1F}")
      }
        .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " -•*\t.;|")) }.filter { !$0.isEmpty }
      guard let seg = segments.first(where: { containsLoosely($0, key) }) else { continue }
      let lower = seg.lowercased()
      if lower.contains("dob") || lower.contains("birth") || lower.hasPrefix("patient") { continue }
      let shown = String(seg.prefix(90))
      if !dates.contains(shown) { dates.append(shown) }
    }

    let plainSource = source.replacingOccurrences(of: ",", with: "")
    let amount = firstNumber(d.amountYouMayOwe).map { n in
      plainSource.range(of: #"\$\s?"# + NSRegularExpression.escapedPattern(for: String(format: "%.2f", n)) + #"(?!\d)"#,
                        options: .regularExpression) != nil
      || plainSource.range(of: #"\$\s?"# + NSRegularExpression.escapedPattern(for: String(format: "%.0f", n)) + #"(?![\d.])"#,
                           options: .regularExpression) != nil } == true
      ? d.amountYouMayOwe : ""

    return MedicalResult(documentType: d.documentType, issuer: d.issuer, summary: d.plainSummary,
                         labs: labs, medicines: medicines, dates: dates,
                         questions: d.questionsForDoctor, amountYouMayOwe: amount,
                         millis: millis, corrections: corrections)
  }

  static func stopLines(in source: String) -> [CheckedMedicine] {
    source.components(separatedBy: .newlines).filter(isStopInstruction).map {
      CheckedMedicine(name: "See instruction", dose: "", instructions: $0.trimmingCharacters(in: CharacterSet(charactersIn: " -•*\t")),
                      copiedFromDocument: false, stop: true)
    }
  }

  static func firstNumber(_ s: String) -> Double? {
    guard let r = s.range(of: #"-?\d[\d,]*(\.\d+)?"#, options: .regularExpression) else { return nil }
    return Double(s[r].replacingOccurrences(of: ",", with: ""))
  }

  /// Rejects things the model calls "results" that are really names, IDs, dates or narrative.
  static func looksLikeLabValue(_ item: LabItem, in source: String) -> Bool {
    let junk = ["patient", "name", "account", "acct", "provider", "physician", "comment", "date", "dob", "mrn",
                "collected", "reported", "sex", "age", "doctor", "ordering", "specimen", "page"]
    let n = item.name.lowercased()
    if junk.contains(where: { n.contains($0) }) { return false }
    if item.value.range(of: #"\d{1,2}/\d{1,2}/\d{2,4}"#, options: .regularExpression) != nil { return false }
    guard firstNumber(item.value) != nil else { return false }
    return containsLoosely(source, item.value) && containsLoosely(source, item.name)
  }

  /// "STOP taking ibuprofen" or "Discontinue …" — but not "do not stop taking" or "stop if rash".
  static func isStopInstruction(_ text: String) -> Bool {
    let t = text.lowercased()
    if t.contains("not stop") || t.contains("don't stop") || t.contains("do not discontinue") { return false }
    guard let re = try? NSRegularExpression(pattern: #"^[\W_]*(stop|discontinue)\b(?!\s+(if|when|after))"#, options: [.caseInsensitive, .anchorsMatchLines]) else { return false }
    return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

  /// The document's own line(s) for a medicine: the line naming it (preferring the one with the same
  /// dose), plus continuation lines such as taper steps or "TAKE …" directions.
  static func drugBlock(for name: String, fullName: String, dose: String, in lines: [String], excluding used: Set<Int>) -> (Int, String)? {
    let candidates = lines.indices.filter { !used.contains($0) && containsLoosely(lines[$0], name) }
    guard !candidates.isEmpty else { return nil }
    let doseNumbers = numbers(in: dose)
    let byFullName = candidates.filter { containsLoosely(lines[$0], fullName) }
    let pool = byFullName.isEmpty ? candidates : byFullName
    let start = pool.first { i in doseNumbers.contains { numbers(in: lines[i]).contains($0) } } ?? pool[0]
    var out = lines[start].trimmingCharacters(in: CharacterSet(charactersIn: " -•*\t"))
    var j = start + 1
    while j < lines.count, j <= start + 6 {
      let raw = lines[j]
      let t = raw.trimmingCharacters(in: .whitespaces)
      let lower = t.lowercased()
      let continues = !t.isEmpty && (lower.hasPrefix("then") || lower.hasPrefix("take") || lower.hasPrefix("use")
                                     || lower.hasPrefix("apply") || lower.hasPrefix("day") || lower.hasPrefix("followed by"))
      _ = raw
      let newItem = t.hasPrefix("-") || t.hasPrefix("•") || t.uppercased().hasPrefix("NEW") || t.uppercased().hasPrefix("STOP")
                    || t.uppercased().hasPrefix("CHANGED") || t.uppercased().hasPrefix("CONTINUE")
      guard continues, !newItem else { break }
      out += " " + t
      j += 1
    }
    return (start, out)
  }

  /// "STOP ibuprofen 200 mg" is about a medicine; "Stop smoking" is not.
  static func mentionsMedicine(_ line: String) -> Bool {
    line.range(of: #"(?i)\b\d+(\.\d+)?\s?(mg|mcg|ml|units?)\b|\b(tablet|capsule|pill|medicine|medication|inhaler|injection|patch|drops)s?\b|\(.*(advil|motrin|aleve|tylenol).*\)|\b[a-z]+(pril|olol|statin|sartan|prazole|mycin|cillin|profen|xaban|formin|done|pam|lam)\b"#,
               options: .regularExpression) != nil
  }

  /// Lines listed under a header such as "STOP taking these medicines:" (until a blank line or new header).
  static func stopSectionLines(_ lines: [String]) -> Set<Int> {
    var out = Set<Int>()
    var inStop = false
    for (i, line) in lines.enumerated() {
      let t = line.trimmingCharacters(in: .whitespaces)
      if t.isEmpty { inStop = false; continue }
      if t.hasSuffix(":") {
        let l = t.lowercased()
        inStop = (l.contains("stop") || l.contains("discontinue")) && !l.contains("not stop") && !l.contains("don't stop")
        continue
      }
      if inStop { out.insert(i) }
    }
    return out
  }

  static func numbers(in s: String) -> [Double] {
    guard let re = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
    let ns = s as NSString
    return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { Double(ns.substring(with: $0.range)) }
  }

  static func normalize(_ s: String) -> String {
    s.lowercased().filter { $0.isLetter || $0.isNumber }
  }

  static func containsLoosely(_ haystack: String, _ needle: String) -> Bool {
    let n = needle.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    guard !n.isEmpty else { return false }
    let h = haystack.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    return h.contains(n)
  }

  static func birthDateStrings(in source: String) -> [String] {
    let pattern = #"(?:DOB|D\.O\.B\.|date of birth|birth ?date|fecha de nacimiento)\s*:?\s*(\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|[A-Z][a-z]+ \d{1,2}, \d{4})"#
    guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
    let ns = source as NSString
    return re.matches(in: source, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
  }

  private static func monthDate(_ s: String) -> String? {
    s.range(of: #"(?i)\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? \d{1,2},? \d{4}"#,
            options: .regularExpression).map { String(s[$0]) }
  }

  private static func datePart(_ s: String) -> String? {
    s.range(of: #"\d{1,2}/\d{1,2}/\d{2,4}"#, options: .regularExpression).map { String(s[$0]) }
  }
}

/// Reads "Test  value unit  (range)  H/L" lines from a lab report.
enum LabRangeParser {
  struct Line: Sendable { var name: String; var value: String; var range: String; var flag: LabFlag }

  static func parse(_ text: String) -> [Line] {
    let num = #"-?\d{1,3}(?:,\d{3})+(?:\.\d+)?(?![\d,])|-?\d+(?:\.\d+)?(?![\d,])"#
    let flag = #"(HH|LL|H|L|A|\*|High|Low|HIGH|LOW|Abnormal|ABNORMAL)"#
    let unit = #"((?:10\^\d+/[A-Za-zµ]+|[A-Za-zµ%/][A-Za-zµ%/0-9.\^*]*)?)"#
    let pattern = #"^[ \t]*([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9 ,/()%#.\-]*?)[ \t]+([<>]?(?:"# + num + #"))[ \t]*(?:"# + flag + #"[ \t]+)?"#
      + unit + #"(?:[ \t]+"# + flag + #")?[ \t]*\(?[ \t]*(?:Ref(?:erence)?(?: range)?[ \t]*:?[ \t]*)?((?:<=|>=|<|>|≤|≥)[ \t]*(?:"# + num
      + #")|(?:"# + num + #")[ \t]*(?:-|–|to)[ \t]*(?:"# + num + #"))[ \t]*\)?[ \t]*"# + flag + #"?[ \t]*$"#
    guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
    var out: [Line] = []
    for rawLine in text.components(separatedBy: .newlines) where rawLine.count <= 200 {
      let ns = rawLine as NSString
      guard let m = re.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) else { continue }
      func g(_ i: Int) -> String? {
        let r = m.range(at: i); return r.location == NSNotFound || r.length == 0 ? nil : ns.substring(with: r)
      }
      // Phone numbers ("(555) 210-4411"), prescription and account numbers are not lab rows.
      if rawLine.range(of: #"\(?\d{3}\)?[ .-]\d{3}-\d{4}|\b(?i:rx|acct|account|mrn|phone|fax|tel)\b|#"#,
                       options: .regularExpression) != nil { continue }
      // Table headers and OCR fragments ("Result Flag Units Reference", "U/L 7 -") are not test names.
      if let n = g(1) {
        let lower = n.lowercased()
        let letters = n.filter(\.isLetter).count
        let header = ["result", "flag", "units", "reference", "range", "test name", "u/l", "mg/dl"].contains { lower.contains($0) }
        if header || letters < 2 || Double(letters) / Double(max(n.count, 1)) < 0.6 || n.hasSuffix("-") { continue }
      }
      guard let name = g(1), let v = g(2), let range = g(6),
            let value = Double(v.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "<>")))
      else { continue }
      let unitText = g(4) ?? ""
      // A value like "<5" can't be compared with a range: don't guess.
      var flag: LabFlag = (v.hasPrefix("<") || v.hasPrefix(">")) ? .unknown : flagFor(value: value, range: range)
      if let marker = (g(3) ?? g(5) ?? g(7))?.uppercased() {
        let markerFlag: LabFlag? = marker.hasPrefix("H") ? .high : (marker.hasPrefix("L") ? .low : nil)
        if let mf = markerFlag {
          // The lab's own marker wins, unless it contradicts the printed range (then don't guess).
          if flag == .unknown || flag == mf || flag == .normal { flag = mf } else { flag = .unknown }
        } else if flag == .normal {
          flag = .unknown   // "A" / "*" = abnormal without a direction
        }
      }
      out.append(Line(name: name.trimmingCharacters(in: .whitespaces),
                      value: unitText.isEmpty ? v : "\(v) \(unitText)", range: range, flag: flag))
    }
    return out
  }

  static func flagFor(value: Double, range: String) -> LabFlag {
    let r = range.replacingOccurrences(of: " to ", with: "-").replacingOccurrences(of: " ", with: "")
      .replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "–", with: "-")
      .replacingOccurrences(of: "≤", with: "<=").replacingOccurrences(of: "≥", with: ">=")
    // Numbers, keeping a leading minus only at the start of the range ("-2-2" → -2 and 2).
    var nums: [Double] = []
    if let re = try? NSRegularExpression(pattern: #"(?:(?<=^)|(?<=[<>=]))-?\d+(?:\.\d+)?|\d+(?:\.\d+)?"#) {
      let ns = r as NSString
      nums = re.matches(in: r, range: NSRange(location: 0, length: ns.length)).compactMap { Double(ns.substring(with: $0.range)) }
    }
    if r.hasPrefix("<="), let hi = nums.first { return value <= hi ? .normal : .high }
    if r.hasPrefix("<"), let hi = nums.first { return value < hi ? .normal : .high }
    if r.hasPrefix(">="), let lo = nums.first { return value >= lo ? .normal : .low }
    if r.hasPrefix(">"), let lo = nums.first { return value > lo ? .normal : .low }
    if nums.count == 2 { return value < nums[0] ? .low : (value > nums[1] ? .high : .normal) }
    return .unknown
  }
}
