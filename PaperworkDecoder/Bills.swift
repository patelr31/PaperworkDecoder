import Foundation
import FoundationModels
import FirebaseCore
import FirebaseAILogic

// MARK: - Medical bills & insurance statements (EOBs): on-device only
//
// Bills and EOBs are explained only by Apple's on-device model. Every amount must be printed on the
// document, the math is re-checked in code, duplicate charges are flagged, "This is not a bill" is
// detected, and appeal deadlines are computed from the notice date. Nothing here goes to the cloud.

@Generable
struct BillLine: Sendable {
  @Guide(description: "Date of service, copied exactly. Empty if none.")
  var date: String
  @Guide(description: "Service or item, copied from the document")
  var description: String
  @Guide(description: "Procedure code (CPT/HCPCS) if printed. Empty if none.")
  var code: String
  @Guide(description: "Amount charged for this line, copied exactly")
  var charged: String
}

@Generable
struct BillDecoded: Sendable {
  @Guide(description: "Kind of document, 2-5 plain words, e.g. 'Hospital bill', 'Insurance explanation of benefits', 'Claim denial'")
  var documentType: String
  @Guide(description: "Hospital, clinic or lab that provided the care. Empty if none.")
  var provider: String
  @Guide(description: "Insurance company or health plan. Empty if none.")
  var insurer: String
  @Guide(description: "What this document means for the reader, in 1-2 short plain sentences")
  var plainSummary: String
  @Guide(description: "Total amount charged or billed, copied exactly. Empty if none.")
  var totalBilled: String
  @Guide(description: "Amount the insurance or plan paid, copied exactly. Empty if none.")
  var insurancePaid: String
  @Guide(description: "Discounts or adjustments, copied exactly. Empty if none.")
  var adjustments: String
  @Guide(description: "Amount the patient owes or may owe, copied exactly. Empty if none.")
  var patientOwes: String
  @Guide(description: "Payment due date, copied exactly. Empty if none.")
  var dueDate: String
  @Guide(description: "Why a claim was denied or not fully paid, in plain words. Empty if nothing was denied.")
  var denialReason: String
  @Guide(description: "Charges listed on the document", .maximumCount(12))
  var lines: [BillLine]
  @Guide(description: "1 to 3 concrete next steps, each starting with a verb", .count(1...3))
  var nextSteps: [String]
  @Guide(description: "Insurance or billing terms in the document a patient may not know, e.g. 'prior authorization', 'coinsurance'", .maximumCount(5))
  var jargon: [String]
}

struct CheckedBillLine: Sendable, Hashable {
  var date: String
  var description: String
  var code: String
  var charged: String
  var possibleDuplicate: Bool
}

struct BillResult: Sendable {
  var documentType: String
  var provider: String
  var insurer: String
  var summary: String
  var isNotABill: Bool
  var totalBilled: String
  var insurancePaid: String
  var adjustments: String
  var patientOwes: String
  var dueDate: String
  var denialReason: String
  var appealDeadline: String        // computed in code from "within N days of <date>"
  var mathCheck: MathCheck
  var lines: [CheckedBillLine]
  var nextSteps: [String]
  var lookups: [String]             // terms and codes the user can look up (no personal data)
  var millis: Int
  var corrections: Int
  var fromPhoto = false

  enum MathCheck: Sendable, Equatable {
    case addsUp, doesNotAddUp(String), notEnoughInfo
  }
}

@MainActor
final class BillDecoder {
  private let instructions =
    "You help people understand their own medical bills and insurance statements. Explain in plain English. Copy amounts, codes and dates exactly. Do not give legal advice."
  private var model: SystemLanguageModel { SystemLanguageModel(guardrails: .permissiveContentTransformations) }

  func decode(_ text: String, statusIfUnavailable: String, fromPhoto: Bool = false) async throws -> BillResult {
    guard SystemLanguageModel.default.isAvailable else { throw MedicalError.onDeviceUnavailable(statusIfUnavailable) }
    guard text.count <= MedicalDecoder.characterBudget else { throw MedicalError.tooLong }
    let start = Date()
    let decoded: BillDecoded
    do {
      // Apple's guardrails reject many bills in structured (guided) mode, while plain text can use the
      // permissive content-transformation mode. So ask for "KEY: value" lines and parse them in code.
      let session = LanguageModelSession(model: model, instructions: instructions)
      let reply = try await session.respond(to: Self.format + "\nWrite every value in English.\nDocument:\n\(text)").content
      decoded = Self.parse(reply)
    } catch {
      let d = String(describing: error).lowercased()
      appLog.error("Bill decode failed: \(String(describing: type(of: error)), privacy: .public)")
      if d.contains("contextwindow") || d.contains("context window") { throw MedicalError.tooLong }
      throw MedicalError.declined
    }
    var r = BillVerifier.verify(decoded, against: text, millis: Int(Date().timeIntervalSince(start) * 1000))
    r.fromPhoto = fromPhoto
    return r
  }

  static let format = """
  Answer using exactly these lines (leave the value empty if the document doesn't say):
  TYPE: kind of document in 2-5 words
  PROVIDER: hospital, clinic or lab
  INSURER: insurance company or plan
  SUMMARY: what this means for the reader in 1-2 plain sentences
  BILLED: total charged, copied exactly
  PAID: amount insurance paid, copied exactly
  ADJUSTMENTS: discounts or adjustments, copied exactly
  OWES: amount the patient owes or may owe, copied exactly
  DUE: payment due date, copied exactly
  DENIAL: why a claim was denied or not fully paid, in plain words
  STEP: a next step starting with a verb
  STEP: another next step
  TERM: an insurance or billing term a patient may not know
  TERM: another term
  """

  static func parse(_ reply: String) -> BillDecoded {
    var f: [String: String] = [:]
    var steps: [String] = [], terms: [String] = []
    for raw in reply.components(separatedBy: .newlines) {
      let line = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "*-• "))
      guard let colon = line.firstIndex(of: ":") else { continue }
      let key = line[..<colon].uppercased().trimmingCharacters(in: .whitespaces)
      var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
      if ["none", "n/a", "na", "not stated", "not applicable", "unknown", "-"].contains(value.lowercased()) { value = "" }
      switch key {
      case "STEP":
        let step = value.prefix(1).uppercased() + value.dropFirst()
        let key = MedicalVerifier.normalize(step)
        if !value.isEmpty, steps.count < 3, !steps.contains(where: { MedicalVerifier.normalize($0) == key }) { steps.append(step) }
      case "TERM": if !value.isEmpty, terms.count < 5 { terms.append(value) }
      default: if f[key] == nil { f[key] = value }
      }
    }
    if steps.isEmpty { steps = ["Call the billing office or your insurer if anything here is unclear"] }
    return BillDecoded(documentType: f["TYPE"] ?? "Medical bill", provider: f["PROVIDER"] ?? "", insurer: f["INSURER"] ?? "",
                       plainSummary: f["SUMMARY"] ?? "", totalBilled: f["BILLED"] ?? "", insurancePaid: f["PAID"] ?? "",
                       adjustments: f["ADJUSTMENTS"] ?? "", patientOwes: f["OWES"] ?? "", dueDate: f["DUE"] ?? "",
                       denialReason: f["DENIAL"] ?? "", lines: [], nextSteps: steps, jargon: terms)
  }

  /// Drafts an appeal or itemized-bill request letter on the device. The user reviews and sends it.
  func draftLetter(for bill: BillResult, document: String) async throws -> String {
    let session = LanguageModelSession(model: model, instructions: instructions)
    let ask = bill.denialReason.isEmpty
      ? "a short, polite letter asking the provider for an itemized bill and an explanation of the charges"
      : "a short, polite appeal letter asking the insurer to reconsider the denied claim (reason: \(bill.denialReason))"
    let prompt = """
    Write \(ask). Use placeholders like [Your name], [Member ID], [Claim number] and [Date] instead of personal \
    details. Mention the provider, the date of service and the amounts from the document. Keep it under 200 words. \
    Do not invent facts.
    Document:
    \(document)
    """
    return try await session.respond(to: prompt).content
  }
}

// MARK: - Deterministic checks

enum BillVerifier {
  static func verify(_ d: BillDecoded, against source: String, millis: Int) -> BillResult {
    var corrections = 0
    func checked(_ amount: String) -> String {
      guard !amount.isEmpty else { return "" }
      if amountInDocument(amount, source) { return amount }
      corrections += 1
      return ""
    }
    let notABill = source.uppercased().contains("NOT A BILL")
    let billed = checked(d.totalBilled)
    let paid = checked(d.insurancePaid)
    let adj = checked(d.adjustments)
    let owes = checked(d.patientOwes)

    // Lines: charges printed in the document (read in code), plus any the model listed; flag duplicates.
    var lines: [CheckedBillLine] = chargeLines(in: source)
    for l in d.lines {
      guard amountInDocument(l.charged, source), MedicalVerifier.containsLoosely(source, l.description) ||
              (!l.code.isEmpty && source.contains(l.code)) else { corrections += 1; continue }
      lines.append(CheckedBillLine(date: l.date, description: l.description,
                                   code: !l.code.isEmpty && source.contains(l.code) ? l.code : "",
                                   charged: l.charged, possibleDuplicate: false))
    }
    for i in lines.indices {
      let key = dupKey(lines[i])
      if lines.filter({ dupKey($0) == key }).count > 1 { lines[i].possibleDuplicate = true }
    }

    // Math: billed − paid − adjustments should equal what the patient owes.
    var math = BillResult.MathCheck.notEnoughInfo
    if !notABill, let b = money(billed), let o = money(owes), !(paid.isEmpty && adj.isEmpty) {
      let expected = abs(b) - abs(money(paid) ?? 0) - abs(money(adj) ?? 0)
      math = abs(expected - abs(o)) < 0.05 ? .addsUp : .doesNotAddUp(String(format: "$%.2f", expected))
    }

    // Jargon and codes the user can look up in the cloud: generic terms only, never personal details.
    var lookups: [String] = []
    for term in d.jargon {
      let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
      if t.count >= 4, t.filter(\.isLetter).count >= 4, !t.lowercased().hasPrefix("cpt"),
         TermLookup.isSafe(t), MedicalVerifier.containsLoosely(source, t) || commonTerms.contains(t.lowercased()),
         !lookups.contains(where: { $0.lowercased() == t.lowercased() }) {
        lookups.append(t)
      }
    }
    for code in procedureCodes(in: source) where lookups.count < 7 { lookups.append("CPT \(code)") }

    let provider = MedicalVerifier.containsLoosely(source, d.provider) ? d.provider : ""
    let insurer = MedicalVerifier.containsLoosely(source, d.insurer) ? d.insurer : ""
    return BillResult(documentType: d.documentType, provider: provider, insurer: insurer, summary: d.plainSummary,
                      isNotABill: notABill, totalBilled: billed, insurancePaid: paid, adjustments: adj,
                      patientOwes: owes, dueDate: dueDateOnPaymentLine(d.dueDate, source),
                      denialReason: d.denialReason, appealDeadline: appealDeadline(in: source) ?? "",
                      mathCheck: math, lines: lines, nextSteps: d.nextSteps,
                      lookups: Array(lookups.prefix(7)), millis: millis, corrections: corrections)
  }

  /// A due date counts only if it's printed on a line about paying ("Please pay by", "Payment due").
  static func dueDateOnPaymentLine(_ date: String, _ source: String) -> String {
    guard !date.isEmpty else { return "" }
    let ok = source.components(separatedBy: .newlines).contains { line in
      let l = line.lowercased()
      return MedicalVerifier.containsLoosely(line, date) && (l.contains("due") || l.contains("pay by") || l.contains("please pay"))
    }
    return ok ? date : ""
  }

  static let commonTerms: Set<String> = ["prior authorization", "coinsurance", "copay", "deductible", "out-of-pocket maximum",
                                         "explanation of benefits", "allowed amount", "in-network", "out-of-network",
                                         "balance billing", "adjustment", "patient responsibility", "appeal"]

  static func money(_ s: String) -> Double? {
    guard let r = s.range(of: #"\d[\d,]*(\.\d{1,2})?"#, options: .regularExpression) else { return nil }
    let v = Double(s[r].replacingOccurrences(of: ",", with: ""))
    return s.contains("-") && (s.firstIndex(of: "-")! < r.lowerBound) ? v.map { -$0 } : v
  }

  /// "$2,310.00" counts only if that exact amount is printed (with or without "$" and commas).
  static func amountInDocument(_ amount: String, _ source: String) -> Bool {
    guard let v = money(amount) else { return false }
    let plain = source.replacingOccurrences(of: ",", with: "")
    let cents = String(format: "%.2f", abs(v))
    return plain.range(of: #"(?<![\d.])"# + NSRegularExpression.escapedPattern(for: cents) + #"(?!\d)"#,
                       options: .regularExpression) != nil
  }

  /// "within 180 days of the date of this notice (November 20, 2026)" → May 19, 2027.
  static func appealDeadline(in source: String) -> String? {
    let ns = source as NSString
    let pattern = #"(?i)within\s+(\d{1,3})\s+days\s+(?:of|from|after)\s+[^()\d]{0,60}?\(?\s*((?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{1,2},\s+\d{4}|\d{1,2}/\d{1,2}/\d{4})\s*\)?"#
    var days: Int?
    var dateText: String?
    if let re = try? NSRegularExpression(pattern: pattern),
       let m = re.firstMatch(in: source, range: NSRange(location: 0, length: ns.length)) {
      days = Int(ns.substring(with: m.range(at: 1))); dateText = ns.substring(with: m.range(at: 2))
    } else if let re = try? NSRegularExpression(pattern: #"(?i)within\s+(\d{1,3})\s+days\s+(?:of|from|after)\s+(?:the\s+)?(?:date\s+of\s+)?(?:this\s+)?(?:notice|letter|denial|decision|statement)"#),
              let m = re.firstMatch(in: source, range: NSRange(location: 0, length: ns.length)) {
      // "within 180 days of the date of this notice" with the date printed elsewhere ("Date of notice: …").
      days = Int(ns.substring(with: m.range(at: 1)))
      let label = #"(?i)(?:date of (?:this )?(?:notice|letter|denial|decision)|notice date|letter date|date of statement|statement date)\s*:?\s*((?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{1,2},\s+\d{4}|\d{1,2}/\d{1,2}/\d{4})"#
      if let lr = try? NSRegularExpression(pattern: label),
         let lm = lr.firstMatch(in: source, range: NSRange(location: 0, length: ns.length)) {
        dateText = ns.substring(with: lm.range(at: 1))
      }
    }
    guard let days, let dateText else { return nil }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
    var start: Date?
    for fmt in ["MMMM d, yyyy", "MMM d, yyyy", "MMM. d, yyyy", "MM/dd/yyyy", "M/d/yyyy"] {
      f.dateFormat = fmt
      if let d = f.date(from: dateText) { start = d; break }
    }
    guard let s = start, let deadline = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: s) else { return nil }
    f.dateFormat = "MMMM d, yyyy"
    return "\(f.string(from: deadline)) (\(days) days from \(dateText))"
  }

  static func procedureCodes(in source: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: #"\b([0-9]{4}[0-9A-Z]|[A-Z][0-9]{4})\b"#) else { return [] }
    let ns = source as NSString
    var out: [String] = []
    for m in re.matches(in: source, range: NSRange(location: 0, length: ns.length)) {
      let code = ns.substring(with: m.range(at: 1))
      // Only codes on a line labelled as a procedure/CPT code (not ZIP codes, years or amounts).
      let line = ns.substring(with: ns.lineRange(for: m.range)).lowercased()
      if (line.contains("cpt") || line.contains("hcpcs") || line.contains("procedure code") || line.contains("code:"))
          && !line.contains("zip") && !out.contains(code) { out.append(code) }
    }
    return out
  }

  private static func dupKey(_ l: CheckedBillLine) -> String {
    MedicalVerifier.normalize(l.date + l.code + l.description) + "|" + String(money(l.charged) ?? 0)
  }

  /// Charge lines read straight from the document: a description and an amount, excluding totals.
  static func chargeLines(in source: String) -> [CheckedBillLine] {
    let skip = ["total", "paid", "payment", "adjust", "owe", "balance", "due", "deductible", "plan paid", "insurance",
                "medicare", "medicaid", "you may", "responsib", "billed:", "saving", "discount"]
    var out: [CheckedBillLine] = []
    for raw in source.components(separatedBy: .newlines) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      guard let r = line.range(of: #"\$\s?\d[\d,]*\.\d{2}"#, options: [.regularExpression, .backwards]) else { continue }
      let lower = line.lowercased()
      if skip.contains(where: { lower.contains($0) }) { continue }
      var desc = String(line[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
      let code = desc.range(of: #"\b(?:CPT|HCPCS)?\s?([0-9]{4}[0-9A-Z]|[A-Z][0-9]{4})\b"#, options: .regularExpression)
        .map { String(desc[$0]).replacingOccurrences(of: "CPT", with: "").trimmingCharacters(in: .whitespaces) } ?? ""
      var date = ""
      if let d = desc.range(of: #"\d{1,2}/\d{1,2}/\d{2,4}"#, options: .regularExpression) { date = String(desc[d]); desc.removeSubrange(d) }
      desc = desc.replacingOccurrences(of: #"\(\s*CPT\s*[0-9A-Z]{5}\s*\)"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: CharacterSet(charactersIn: " -–:·"))
      guard desc.filter(\.isLetter).count >= 3, desc.count <= 80 else { continue }
      out.append(CheckedBillLine(date: date, description: desc, code: code, charged: String(line[r]), possibleDuplicate: false))
    }
    return out
  }

  /// Lines printed twice in the document (same text, same amount) that the model collapsed into one.
  static func duplicateLinesInSource(_ source: String, existing: [CheckedBillLine]) -> [CheckedBillLine] {
    let lines = source.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { $0.range(of: #"\$?\d[\d,]*\.\d{2}"#, options: .regularExpression) != nil && $0.count > 8 }
    var counts: [String: Int] = [:]
    for l in lines { counts[MedicalVerifier.normalize(l), default: 0] += 1 }
    var out: [CheckedBillLine] = []
    for (key, n) in counts where n > 1 {
      guard let original = lines.first(where: { MedicalVerifier.normalize($0) == key }) else { continue }
      let already = existing.filter { MedicalVerifier.containsLoosely(original, $0.description) }.count
      let amount = original.range(of: #"\$?\d[\d,]*\.\d{2}"#, options: .regularExpression).map { String(original[$0]) } ?? ""
      for _ in 0..<max(0, n - already) {
        out.append(CheckedBillLine(date: "", description: original, code: "", charged: amount, possibleDuplicate: true))
      }
    }
    return out
  }
}

// MARK: - Cloud lookups that never include personal data

/// Explains a billing term or procedure code with Gemini through Firebase AI Logic. Only the term itself
/// ("prior authorization", "CPT 72148") is sent — never the document — and only after the user allows it.
enum TermLookup {
  static func isSafe(_ term: String) -> Bool {
    guard !term.isEmpty, term.count <= 40 else { return false }
    // Reject anything that looks personal: names, IDs, long numbers, dates, money.
    if Redactor.redact(term).text != term { return false }
    if term.range(of: #"\d{6,}|\d{1,2}/\d{1,2}|\$"#, options: .regularExpression) != nil { return false }
    return true
  }

  @MainActor
  static func explain(_ term: String) async throws -> String {
    guard isSafe(term) else { throw DecoderError.medicalNeedsOnDevice("") }
    guard FirebaseApp.app() != nil else { throw DecoderError.firebaseNotConfigured }
    let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(modelName: Decoder.cloudModelName)
    let prompt = """
    Explain the US health insurance or medical billing term "\(term)" in 2-3 short plain-English sentences for a \
    patient. If it is a CPT or HCPCS code, say what kind of service it usually describes. General information only; \
    no medical or legal advice.
    """
    return try await model.generateContent(prompt).text ?? "No answer."
  }
}
