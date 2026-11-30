import Foundation
import FoundationModels
import FirebaseCore
import FirebaseAILogic
import NaturalLanguage
import Vision
import UIKit

// MARK: - Structured result (same schema on-device and in the cloud)

@Generable
enum Urgency: String, Sendable {
  case actNow
  case soon
  case justInfo
}

@Generable
struct Decoded: Sendable {
  @Guide(description: "What kind of document this is, in 2-5 plain words")
  var documentType: String
  @Guide(description: "Who sent it: the organization")
  var sender: String
  @Guide(description: "What this letter means for the reader, in 1-2 short sentences")
  var plainSummary: String
  @Guide(description: "Money the reader owes now. Not a possible late fee. Empty string if already paid, like a receipt.")
  var amountDue: String
  @Guide(description: "The most important deadline exactly as written. Empty string if none.")
  var deadline: String
  @Guide(description: "1 to 3 concrete next steps", .count(1...3))
  var nextSteps: [String]
  @Guide(description: "What happens if ignored. Empty string if nothing.")
  var ifIgnored: String
  var urgency: Urgency
}

enum Engine: String, Sendable {
  case onDevice = "On-device · Apple Foundation Models"
  case cloud = "Cloud · Gemini via Firebase AI Logic"
}

struct DecodeResult: Sendable {
  var decoded: Decoded
  var engine: Engine
  var reason: String
  var millis: Int
  var onDeviceError: String? = nil
  var isReceipt = false
  var isLikelyScam = false
}

struct Answer: Sendable {
  var question: String
  var text: String
  var sources: [Source]
  var grounded: Bool
  var millis: Int
}

struct Source: Sendable, Hashable {
  var title: String
  var url: String
}

// MARK: - Hybrid engine

/// Decodes on-device first (private, offline, free). Falls back to Gemini through Firebase AI Logic
/// when the phone can't run Apple's model, the letter is too long for the on-device context window,
/// or the on-device call fails. Only the redacted text is ever sent to the cloud.
@MainActor
final class Decoder {
  static let cloudModelName = "gemini-3.5-flash-lite"
  /// Apple's on-device model has a 4,096-token context. Leave room for instructions and output.
  static let onDeviceCharacterBudget = 7_000

  // Kept short and neutral: longer wording trips the on-device model's safety filter.
  private let instructions =
    "You help people understand official paperwork. Always answer in plain English. Copy amounts and dates exactly."

  var forceCloud = false
  /// The user agreed to send redacted letters to Google Gemini (Apple guideline 5.1.2(i)).
  var cloudConsent = false
  /// After the user allows the cloud, the retry skips the on-device attempt that already failed.
  var skipOnDeviceOnce = false

  var onDeviceStatus: String {
    switch SystemLanguageModel.default.availability {
    case .available: return "Apple Intelligence ready"
    case .unavailable(.deviceNotEligible): return "This phone can't run Apple's model"
    case .unavailable(.appleIntelligenceNotEnabled): return "Apple Intelligence is off"
    case .unavailable(.modelNotReady): return "Apple's model is still downloading"
    default: return "On-device model unavailable"
    }
  }

  func decode(original: String, redacted: String) async throws -> DecodeResult {
    let start = Date()
    var reason = ""
    var onDeviceError: String?
    let skipOnDevice = skipOnDeviceOnce
    skipOnDeviceOnce = false
    if forceCloud {
      reason = "Cloud mode (simulating a phone without Apple Intelligence)"
    } else if skipOnDevice {
      reason = "Your iPhone couldn't answer this, so Gemini answered with your permission"
    } else if !SystemLanguageModel.default.isAvailable {
      reason = onDeviceStatus + ", so Gemini answered"
    } else if original.count > Self.onDeviceCharacterBudget {
      reason = "Letter is too long for the on-device model, so Gemini answered"
    } else {
      do {
        let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt(original), generating: Decoded.self)
        return DecodeResult(decoded: LetterChecks.apply(response.content, text: original), engine: .onDevice,
                            reason: "Private: the letter never left this phone",
                            millis: ms(since: start), isReceipt: ReceiptDetector.isReceipt(original),
                            isLikelyScam: ScamDetector.isLikelyScam(original))
      } catch {
        onDeviceError = String(describing: error)
        appLog.error("On-device decode failed: \(String(describing: type(of: error)), privacy: .public) \(String(describing: error), privacy: .private)")
        let described = String(describing: error).lowercased()
        let generationError = error as? LanguageModelSession.GenerationError
        if error is LanguageModelError, described.contains("guardrail") {
          reason = "Apple's on-device safety filter declined this letter, so Gemini answered"
        } else if case .guardrailViolation? = generationError {
          reason = "Apple's on-device safety filter declined this letter, so Gemini answered"
        } else if described.contains("sensitive") || described.contains("unsafe") || described.contains("guardrail") {
          reason = "Apple's on-device safety filter declined this letter, so Gemini answered"
        } else if case .exceededContextWindowSize? = generationError {
          reason = "Letter is too long for the on-device model, so Gemini answered"
        } else if described.contains("context window") {
          reason = "Letter is too long for the on-device model, so Gemini answered"
        } else {
          reason = "On-device model couldn't finish, so Gemini answered"
        }
      }
    }

    // Cloud fallback through Firebase AI Logic: same Foundation Models API, same schema,
    // but only the redacted letter is sent, never medical documents, and only with consent.
    if MedicalContentDetector.looksMedical(original) { throw DecoderError.medicalNeedsOnDevice(reason) }
    guard cloudConsent else { throw DecoderError.needsCloudConsent(reason) }
    guard FirebaseApp.app() != nil else { throw DecoderError.firebaseNotConfigured }
    let gemini = FirebaseAI.firebaseAI(backend: .googleAI()).geminiLanguageModel(name: Self.cloudModelName)
    let cloudPrompt = prompt(redacted)
    let decoded = try await withRetry {
      let session = LanguageModelSession(model: gemini, instructions: self.instructions)
      return try await session.respond(to: cloudPrompt, generating: Decoded.self).content
    }
    return DecodeResult(decoded: LetterChecks.apply(decoded, text: original), engine: .cloud,
                        reason: reason + " · personal details hidden before sending",
                        millis: ms(since: start), onDeviceError: onDeviceError,
                        isReceipt: ReceiptDetector.isReceipt(original),
                            isLikelyScam: ScamDetector.isLikelyScam(original))
  }

  /// Follow-up questions ("Can I appeal this?") go to Gemini with Google Search grounding, using the
  /// redacted letter only.
  func ask(_ rawQuestion: String, redacted: String) async throws -> Answer {
    let question = Redactor.redact(rawQuestion).text
    if MedicalContentDetector.looksMedical(redacted + "\n" + rawQuestion) { throw DecoderError.medicalNeedsOnDevice("") }
    guard cloudConsent else { throw DecoderError.needsCloudConsent("") }
    guard FirebaseApp.app() != nil else { throw DecoderError.firebaseNotConfigured }
    let start = Date()
    let ai = FirebaseAI.firebaseAI(backend: .googleAI())
    let text = """
    \(instructions)
    Prefer official rules (government or company sites). Answer in 3-5 short plain sentences, \
    then a line starting with "Next step:".

    Letter (personal details hidden):
    \"\"\"
    \(redacted.prefix(12_000))
    \"\"\"

    Question: \(question)
    """
    // Try Google Search grounding first; if the project's quota doesn't include grounding
    // (common on the free tier), answer with plain Gemini instead.
    let response: GenerateContentResponse
    var grounded = true
    do {
      response = try await ai.generativeModel(modelName: Self.cloudModelName, tools: [.googleSearch()])
        .generateContent(text)
    } catch {
      appLog.notice("Grounded answer unavailable, using plain Gemini: \(String(describing: type(of: error)), privacy: .public)")
      grounded = false
      response = try await withRetry {
        try await ai.generativeModel(modelName: Self.cloudModelName).generateContent(text)
      }
    }
    var sources: [Source] = []
    for candidate in response.candidates {
      for chunk in candidate.groundingMetadata?.groundingChunks ?? [] {
        if let web = chunk.web, let uri = web.uri {
          let s = Source(title: web.title ?? web.domain ?? "Source", url: uri)
          if !sources.contains(s) { sources.append(s) }
        }
      }
    }
    return Answer(question: question, text: response.text ?? "No answer.",
                  sources: Array(sources.prefix(4)), grounded: grounded, millis: ms(since: start))
  }

  private func prompt(_ letter: String) -> String {
    let hint = ReceiptDetector.isReceipt(letter)
      ? "This is a store receipt. It is already paid, so nothing is owed.\n" : ""
    return hint + "Write every field in English.\nLetter:\n\(letter)"
  }

  /// Retries temporary cloud failures (overloaded model, rate limits, timeouts) with backoff.
  private func withRetry<T>(_ op: () async throws -> T) async throws -> T {
    var delay = 1.0
    var attempt = 0
    while true {
      do { return try await op() } catch {
        let text = String(describing: error)
        let transient = text.range(of: #"httpResponseCode: (429|500|502|503|504)\b|high demand|NSURLErrorDomain.*-1001|timed out"#,
                                   options: .regularExpression) != nil
        attempt += 1
        guard transient, attempt < 3 else { throw error }
        appLog.notice("Cloud call failed (attempt \(attempt, privacy: .public)), retrying")
        try await Task.sleep(for: .seconds(delay))   // throws if the request was cancelled
        delay *= 2
      }
    }
  }

  private func ms(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }
}

/// Gift cards, crypto and wire transfers are classic scam payment demands. When a letter asks for
/// them, the app never repeats the payment instructions; it warns instead.
enum ScamDetector {
  private static let payment = ["gift card", "gift cards", "google play", "itunes", "steam card", "bitcoin", "crypto",
                                "cryptocurrency", "western union", "moneygram", "wire transfer", "bitcoin atm"]
  private static let threats = ["arrest", "arrested", "warrant", "suspend your social security", "suspended", "do not tell",
                                "final warning", "act immediately", "within 24 hours", "legal action", "deportation",
                                "jail", "police", "lawsuit will be filed", "frozen", "keep this confidential"]
  private static func hasWord(_ t: String, _ w: String) -> Bool {
    t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: w) + "\\b", options: .regularExpression) != nil
  }
  static func isLikelyScam(_ text: String) -> Bool {
    let t = text.lowercased()
    return payment.contains { hasWord(t, $0) } && threats.contains { hasWord(t, $0) }
  }

  static func fix(_ d: Decoded) -> Decoded {
    var out = d
    out.amountDue = ""
    out.urgency = .actNow
    out.plainSummary = "This looks like a scam. Real agencies and companies don't ask for gift cards, crypto or wire transfers."
    out.nextSteps = ["Don't pay, and don't call any number in this letter",
                     "Contact the agency using the number on its official website",
                     "Report it at reportfraud.ftc.gov"]
    out.ifIgnored = ""
    out.deadline = ""   // don't repeat the scammer's pressure deadline
    return out
  }
}

enum LetterChecks {
  /// Scam warning, receipts / "not a bill", and a sender that must actually appear in the letter.
  static func apply(_ d: Decoded, text: String) -> Decoded {
    var out = ReceiptDetector.fix(d, text: text)
    if ScamDetector.isLikelyScam(text) { out = ScamDetector.fix(out) }
    // Never tell people to hand over secrets the letter didn't ask for (and never via the app).
    let secrets = ["social security", "ssn", "password", "pin number", " pin ", "bank account number", "card number",
                   "routing number", "verification code", "one-time code"]
    let safeSteps = out.nextSteps.filter { step in
      let l = " " + step.lowercased() + " "
      return !secrets.contains { l.contains($0) }
    }
    if safeSteps.count != out.nextSteps.count {
      out.nextSteps = safeSteps.isEmpty ? ["Contact the sender using the phone number on its official website"] : safeSteps
    }
    if text.uppercased().contains("THIS IS NOT A BILL") { out.deadline = "" }
    if !out.sender.isEmpty, !MedicalVerifier.containsLoosely(text, out.sender) {
      out.sender = ""   // the model named a sender that isn't in the letter: show none rather than a guess
    }
    return out
  }
}

/// Receipts are already paid, but models often report the total as "amount due". This deterministic
/// check makes sure the app never tells someone to pay a receipt again.
enum ReceiptDetector {
  static func isReceipt(_ text: String) -> Bool {
    let t = text.uppercased()
    func has(_ word: String) -> Bool {
      t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b", options: .regularExpression) != nil
    }
    let dueSignals = ["AMOUNT DUE", "BALANCE DUE", "TOTAL DUE", "PAYMENT DUE", "DUE BY", "DUE DATE", "PLEASE PAY",
                      "PAST DUE", "PAY BY", "UNPAID", "INVOICE", "STATEMENT", "MINIMUM PAYMENT", "AUTOPAY",
                      "AMOUNT TO PAY", "ON OR BEFORE", "NEW BALANCE", "CURRENT CHARGES", "REMIT", "BILLING PERIOD",
                      "SERVICE PERIOD", "PREVIOUS BALANCE", "ACCOUNT SUMMARY", "AMOUNT DUE NOW"]
    if dueSignals.contains(where: has) { return false }
    let strong = ["CHANGE DUE", "CASH TEND", "APPROVED", "AUTH CODE", "THANK YOU FOR SHOPPING", "CASHIER",
                  "REG", "SUBTOTAL", "ITEMS SOLD", "TRANSACTION"]
    let cardLast4 = t.range(of: #"(\*{4,}|X{4,})\s?\d{4}\b"#, options: .regularExpression) != nil
    let hits = strong.filter(has).count + (cardLast4 ? 1 : 0)
    return has("TOTAL") && hits >= 2
  }

  static func fix(_ d: Decoded, text: String) -> Decoded {
    if text.uppercased().contains("THIS IS NOT A BILL") {
      var out = d
      out.amountDue = ""
      out.nextSteps = d.nextSteps.filter { !$0.lowercased().hasPrefix("pay") }
      if out.nextSteps.isEmpty { out.nextSteps = ["Keep this for your records and compare it with any bill you receive"] }
      if out.urgency == .actNow { out.urgency = .soon }
      return out
    }
    guard isReceipt(text) else { return d }
    var out = d
    if !out.amountDue.isEmpty { out.amountDue = "" }
    out.nextSteps = d.nextSteps.filter { step in
      let s = step.lowercased()
      return !(s.hasPrefix("pay") || s.contains("pay the") || s.contains("pay $"))
    }
    if out.nextSteps.isEmpty { out.nextSteps = ["Keep this receipt for returns or warranty claims"] }
    if out.plainSummary.lowercased().contains("owe") {
      out.plainSummary = "This is a receipt for a purchase you already paid for."
    }
    out.urgency = .justInfo
    if !out.documentType.lowercased().contains("receipt") { out.documentType = "Receipt" }
    return out
  }
}

enum DecoderError: LocalizedError, Equatable {
  case firebaseNotConfigured
  case needsCloudConsent(String)
  case medicalNeedsOnDevice(String)
  var errorDescription: String? {
    switch self {
    case .firebaseNotConfigured:
      return "Cloud features need Firebase. Add GoogleService-Info.plist to the app."
    case .needsCloudConsent:
      return "This needs Google Gemini in the cloud. Allow it to continue."
    case .medicalNeedsOnDevice:
      return "This looks like a medical document, so it won't be sent to the cloud. You can read it privately on this iPhone instead."
    }
  }
}

/// Health information must not go to the Gemini Developer API (its terms forbid sensitive data and
/// allow human review on the free tier), so medical-looking letters are kept on the device.
enum MedicalContentDetector {
  private static let strong = ["diagnosis", "diagnosed", "prescription", "rx#", "rx #", "discharge instructions", "discharge summary",
                               "lab report", "laboratory", "mrn", "medical record", "explanation of benefits", "date of service",
                               "physician", "hospital", "medicare", "medicaid", "mri", "x-ray", "ct scan", "dosage",
                               "refills", "pharmacy", "prior authorization", "oncology", "chemotherapy", "hiv", "pregnan",
                               "mental health", "therapy", "patient", "paciente", "receta", "diagnóstico", "médico", "laboratorio",
                               "vaccine", "vaccination", "immunization", "immunisation", "booster", "radiology", "ultrasound",
                               "biopsy", "pathology", "allerg", "prescribed"]
  private static let weak = ["clinic", "doctor", "dr.", "medical", "health plan", "insurance", "claim", "procedure", "tablet",
                             "capsule", "symptom", "treatment", "salud", "hospitalización"]
  static func looksMedical(_ text: String) -> Bool {
    let t = text.lowercased()
    func hasWord(_ w: String) -> Bool {
      t.range(of: "(?<![a-záéíóúñ])" + NSRegularExpression.escapedPattern(for: w), options: .regularExpression) != nil
    }
    let strongHits = strong.filter(hasWord).count
    let weakHits = weak.filter(hasWord).count
    // Doses and lab units are strong evidence on their own.
    let doses = t.range(of: #"\b\d+(\.\d+)?\s?(mg|mcg|mmol/l|mg/dl|g/dl)\b"#, options: .regularExpression) != nil
    let strongScore = strongHits + (doses ? 1 : 0)
    // Needs real medical evidence; generic words ("insurance", "claim") alone are not enough.
    return (strongScore >= 1 && strongScore * 2 + weakHits >= 3) || weakHits >= 4
  }
}

// MARK: - On-device privacy filter (no network, no model)

struct Redaction: Sendable {
  var text: String
  var hidden: [String: Int]   // category -> count

  var summary: String {
    let singular = ["addresses": "address", "names": "name", "emails": "email",
                    "phone numbers": "phone number", "account numbers": "account number", "ID numbers": "ID number",
                    "dates of birth": "date of birth", "card numbers": "card number"]
    let parts = hidden.sorted { $0.key < $1.key }.map { key, n in
      "\(n) \(n == 1 ? (singular[key] ?? key) : key)"
    }
    return parts.isEmpty ? "Nothing personal found" : "Hidden on your phone: " + parts.joined(separator: ", ")
  }
}

enum Redactor {
  /// Labels that introduce a person's name on official mail (English and Spanish).
  private static let nameLabels =
    "Patient|Guarantor|Owner|Member|Tenant|Landlord|Insured|Policyholder|Customer|Client|Cliente|Name|Nombre|" +
    "To|Dear|Attn|Attention|Cashier|Beneficiary|Applicant|Taxpayer|Employee|Resident|Estimado|Estimada|Sr\\.|Sra\\.|" +
    "Juror|Defendant|Plaintiff|Debtor|Creditor|Recipient|Addressee|Cardholder|Driver|Registered owner|Respondent|Petitioner|" +
    "Account holder|Holder|Officer|Issued to|Bill to|Ship to|Sold to|Insured name|Subscriber"
  private static let nameWord = "[A-ZÁÉÍÓÚÑ][a-záéíóúñ'’-]+"
  private static let stopWords = "(?:This|That|The|Your|Our|Decision|Number|License|Notice|Appeal|Account|Office|Court|" +
    "Department|Payment|Policy|Claim|Bill|Statement|Letter|Date|Amount|Total|Due|Address|Phone|Email|" +
    "Appeal|Valued|Customer|Sir|Madam|Friend|Member|Services|Service|Of|For|And|Or)"

  static func redact(_ input: String) -> Redaction {
    var text = input
    var hidden: [String: Int] = [:]
    var knownNames: [String] = []

    @discardableResult
    func replace(_ pattern: String, with template: String, label: String, caseInsensitive: Bool = true) -> [String] {
      let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
      guard let re = try? NSRegularExpression(pattern: pattern, options: opts) else { return [] }
      let range = NSRange(text.startIndex..., in: text)
      let matches = re.matches(in: text, range: range)
      guard !matches.isEmpty else { return [] }
      // Capture group 2 (when present) is the sensitive part; group 1 is a label we keep.
      let captured = matches.compactMap { m -> String? in
        let g = m.numberOfRanges > 2 ? 2 : 0
        return Range(m.range(at: g), in: text).map { String(text[$0]) }
      }
      text = re.stringByReplacingMatches(in: text, range: range, withTemplate: template)
      hidden[label, default: 0] += matches.count
      return captured
    }

    // Government IDs
    replace(#"\b\d{3}-\d{2}-\d{4}\b"#, with: "[SSN]", label: "ID numbers")
    replace(#"((?:SSN|social security(?: number| no\.?)?)\s*:?\s*)\d{9}\b"#, with: "$1[SSN]", label: "ID numbers")
    replace(#"((?:MRN|medical record(?: number| no\.?)?)\s*#?:?\s*)[A-Z0-9-]{4,}"#, with: "$1[MRN]", label: "ID numbers")
    // Dates of birth (keep the label, hide the date)
    replace(#"((?:DOB|D\.O\.B\.|date of birth|birth ?date|fecha de nacimiento)\s*:?\s*)(\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|[A-Z][a-z]+ \d{1,2}, \d{4})"#,
            with: "$1[DOB]", label: "dates of birth")
    // Payment cards (masked or full)
    replace(#"(?:\*{4,}|X{4,}|x{4,})[\s-]?\d{4}\b|\b(?:\d{4}[\s-]){3}\d{4}\b|\b\d{15,16}\b"#, with: "[CARD]", label: "card numbers")
    // Emails
    replace(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, with: "[EMAIL]", label: "emails")
    // Phone numbers
    replace(#"\(?\b\d{3}\)?[-.\s]\d{3}[-.\s]\d{4}\b"#, with: "[PHONE]", label: "phone numbers")
    // Account, policy, case, claim, member, parcel numbers: labelled IDs with 5+ digits
    replace(#"(?<=(account|acct|policy|case|claim|member|parcel|\bid|no\.|number|cuenta|n[úu]mero|p[óo]liza|expediente|plate|citation|ticket|license|permit|vin|#)[^\n\d]{0,12})[A-Z0-9-]*\d[\d-]{4,}[A-Z0-9-]*"#,
            with: "[ACCOUNT]", label: "account numbers")
    // Street addresses
    replace(#"\b\d{1,6}\s+(?:(?:[A-Z][a-z]+|[A-Z]{2,})\s){1,3}(?i:St|Street|Ave|Avenue|Rd|Road|Dr|Drive|Ln|Lane|Blvd|Ct|Court|Way|Pl|Place|Pkwy|Hwy|Ter|Cir)\b\.?(?:,?\s*(?:Apt|Apartment|Unit|Suite|Ste|#)\.?\s*[A-Za-z0-9-]+)?"#,
            with: "[ADDRESS]", label: "addresses", caseInsensitive: false)
    // Names that follow a label ("Patient: Robert J. Alvarez", "To: Priya Raman")
    let orgWords = "Services|Service|Center|Centre|Department|Dept|Office|Financial|Management|Unit|Team|Desk|Support|Billing|Plan|Company|Bank|Hospital|Clinic|Market|County|City|State"
    let labelled = replace("((?:\\b(?:\(nameLabels)))\\s*:?\\s+)(?!(?:\(nameWord)\\s+){0,3}(?:\(orgWords))\\b)((?!\(stopWords)\\b)\(nameWord)(?: [A-Z]\\.)?(?: (?!\(stopWords)\\b)\(nameWord)(?: [A-Z]\\.)?){0,2})",
                           with: "$1[NAME]", label: "names", caseInsensitive: false)
    knownNames += labelled

    // Other people's names, found with Apple's on-device NaturalLanguage tagger
    let tagger = NLTagger(tagSchemes: [.nameType])
    tagger.string = text
    var tagged = Set<String>()
    tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                         options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
      let word = String(text[range])
      // Single capitalised words ("HOA", "Agua") are often mislabelled, so only trust full names.
      if tag == .personalName, word.contains(" "), word != word.uppercased(), !word.contains("[") { tagged.insert(word) }
      return true
    }
    for name in tagged.sorted(by: { $0.count > $1.count }) {
      text = text.replacingOccurrences(of: name, with: "[NAME]")
    }
    if !tagged.isEmpty { hidden["names", default: 0] += tagged.count }
    knownNames += tagged

    // The same family name often appears again ("Linda Alvarez" after "Robert J. Alvarez")
    let surnames = Set(knownNames.compactMap { $0.split(separator: " ").last.map(String.init) }
      .filter { $0.count > 2 && $0.first?.isUppercase == true })
    for surname in surnames {
      let pattern = "(?:\(nameWord)\\s+)?\\b\(NSRegularExpression.escapedPattern(for: surname))\\b"
      replace(pattern, with: "[NAME]", label: "names", caseInsensitive: false)
    }

    return Redaction(text: text, hidden: hidden)
  }
}

enum LetterReader {
  /// Reads text from a photo of a letter with Apple's Vision framework, entirely on-device.
  /// Runs off the main thread and respects the photo's orientation (phone photos are often sideways).
  static func text(from image: UIImage) async throws -> String {
    guard let cg = image.cgImage else { return "" }
    let orientation = CGImagePropertyOrientation(image.imageOrientation)
    return try await Task.detached(priority: .userInitiated) {
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
      return rows(from: request.results ?? [])
    }.value
  }
}

extension LetterReader {
  /// Vision returns table columns as separate pieces of text. Group pieces whose vertical centres line
  /// up into one row (left to right), so "Potassium   5.9   HH   3.5-5.1" stays on one line.
  static func rows(from observations: [VNRecognizedTextObservation]) -> String {
    let raw = observations.compactMap { o -> (box: CGRect, text: String, o: VNRecognizedTextObservation)? in
      o.topCandidates(1).first.map { (o.boundingBox, $0.string, o) }
    }
    // Plain letters keep Vision's reading order; only table-like pages (many short pieces) are regrouped.
    let short = raw.filter { $0.box.width < 0.3 }.count
    guard raw.count >= 6, Double(short) / Double(raw.count) > 0.5 else {
      return raw.map(\.text).joined(separator: "\n")
    }
    // Straighten a tilted photo: estimate the page angle from each piece's top edge.
    let angles = raw.compactMap { r -> Double? in
      let dx = r.o.topRight.x - r.o.topLeft.x, dy = r.o.topRight.y - r.o.topLeft.y
      return dx > 0.02 ? atan2(dy, dx) : nil
    }.sorted()
    let tilt = angles.isEmpty ? 0 : angles[angles.count / 2]
    let c = cos(-tilt), sn = sin(-tilt)
    let items = raw.map { r -> (y: Double, h: Double, x: Double, maxX: Double, text: String) in
      let (mx, my) = (r.box.midX, r.box.midY)
      return (mx * sn + my * c, r.box.height, mx * c - my * sn - r.box.width / 2, mx * c - my * sn + r.box.width / 2, r.text)
    }.sorted { $0.y > $1.y }
    var rows: [[(y: Double, h: Double, x: Double, maxX: Double, text: String)]] = []
    for item in items {
      if let last = rows.last {
        let avgY = last.map(\.y).reduce(0, +) / Double(last.count)
        let avgH = last.map(\.h).reduce(0, +) / Double(last.count)
        if abs(item.y - avgY) < 0.45 * min(avgH, item.h) { rows[rows.count - 1].append(item); continue }
      }
      rows.append([item])
    }
    // Side-by-side panels: split a row at a wide gap when each half reads as its own lab line.
    var lines: [String] = []
    for row in rows {
      let sorted = row.sorted { $0.x < $1.x }
      let whole = sorted.map(\.text).joined(separator: "   ")
      var split: [String]? = nil
      for i in 1..<max(sorted.count, 1) where sorted[i].x - sorted[i - 1].maxX > 0.06 {
        let left = sorted[..<i].map(\.text).joined(separator: "   ")
        let right = sorted[i...].map(\.text).joined(separator: "   ")
        if !LabRangeParser.parse(left).isEmpty && !LabRangeParser.parse(right).isEmpty { split = [left, right]; break }
      }
      lines += split ?? [whole]
    }
    return lines.joined(separator: "\n")
  }
}

extension CGImagePropertyOrientation {
  init(_ o: UIImage.Orientation) {
    switch o {
    case .up: self = .up
    case .down: self = .down
    case .left: self = .left
    case .right: self = .right
    case .upMirrored: self = .upMirrored
    case .downMirrored: self = .downMirrored
    case .leftMirrored: self = .leftMirrored
    case .rightMirrored: self = .rightMirrored
    @unknown default: self = .up
    }
  }
}
