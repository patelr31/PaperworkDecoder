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
  @Guide(description: "Money the reader must pay. Empty string if none.")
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
    "You help people understand official paperwork. Explain in plain English. Copy amounts and dates exactly."

  var forceCloud = false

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
    if forceCloud {
      reason = "Cloud mode (simulating a phone without Apple Intelligence)"
    } else if !SystemLanguageModel.default.isAvailable {
      reason = onDeviceStatus + ", so Gemini answered"
    } else if original.count > Self.onDeviceCharacterBudget {
      reason = "Letter is too long for the on-device model, so Gemini answered"
    } else {
      do {
        let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt(original), generating: Decoded.self)
        return DecodeResult(decoded: response.content, engine: .onDevice,
                            reason: "Private: the letter never left this phone",
                            millis: ms(since: start))
      } catch {
        print("On-device decode failed: \(String(reflecting: error))")
        if case LanguageModelSession.GenerationError.guardrailViolation = error {
          reason = "Apple's on-device safety filter declined this letter, so Gemini answered"
        } else if case LanguageModelSession.GenerationError.exceededContextWindowSize = error {
          reason = "Letter is too long for the on-device model, so Gemini answered"
        } else {
          reason = "On-device model couldn't finish, so Gemini answered"
        }
      }
    }

    // Cloud fallback through Firebase AI Logic: same Foundation Models API, same schema,
    // but only the redacted letter is sent.
    guard FirebaseApp.app() != nil else { throw DecoderError.firebaseNotConfigured }
    let gemini = FirebaseAI.firebaseAI(backend: .googleAI()).geminiLanguageModel(name: Self.cloudModelName)
    let session = LanguageModelSession(model: gemini, instructions: instructions)
    let response = try await session.respond(to: prompt(redacted), generating: Decoded.self)
    return DecodeResult(decoded: response.content, engine: .cloud,
                        reason: reason + " · personal details hidden before sending",
                        millis: ms(since: start))
  }

  /// Follow-up questions ("Can I appeal this?") go to Gemini with Google Search grounding, using the
  /// redacted letter only.
  func ask(_ question: String, redacted: String) async throws -> Answer {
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
      appLog.notice("Grounded answer unavailable, using plain Gemini: \(String(describing: error), privacy: .public)")
      grounded = false
      response = try await ai.generativeModel(modelName: Self.cloudModelName).generateContent(text)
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
    "Letter:\n\(letter)"
  }

  private func ms(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }
}

enum DecoderError: LocalizedError {
  case firebaseNotConfigured
  var errorDescription: String? {
    "Cloud features need Firebase. Add GoogleService-Info.plist to the app."
  }
}

// MARK: - On-device privacy filter (no network, no model)

struct Redaction: Sendable {
  var text: String
  var hidden: [String: Int]   // category -> count

  var summary: String {
    let singular = ["addresses": "address", "names": "name", "emails": "email",
                    "phone numbers": "phone number", "account numbers": "account number", "ID numbers": "ID number"]
    let parts = hidden.sorted { $0.key < $1.key }.map { key, n in
      "\(n) \(n == 1 ? (singular[key] ?? key) : key)"
    }
    return parts.isEmpty ? "Nothing personal found" : "Hidden on your phone: " + parts.joined(separator: ", ")
  }
}

enum Redactor {
  static func redact(_ input: String) -> Redaction {
    var text = input
    var hidden: [String: Int] = [:]

    func replace(_ pattern: String, with token: String, label: String) {
      guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }
      let n = re.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
      if n > 0 {
        text = re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: token)
        hidden[label, default: 0] += n
      }
    }

    // Social Security / taxpayer IDs
    replace(#"\b\d{3}-\d{2}-\d{4}\b"#, with: "[SSN]", label: "ID numbers")
    // Emails
    replace(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, with: "[EMAIL]", label: "emails")
    // Phone numbers
    replace(#"\(?\b\d{3}\)?[-.\s]\d{3}[-.\s]\d{4}\b"#, with: "[PHONE]", label: "phone numbers")
    // Account, policy, case, parcel and member numbers: labelled IDs with 5+ digits
    replace(#"(?<=(account|acct|policy|case|claim|member|parcel|id|no\.|number|#)[^\n\d]{0,12})[A-Z0-9-]*\d{5,}[A-Z0-9-]*"#,
            with: "[ACCOUNT]", label: "account numbers")
    // Street addresses
    replace(#"\b\d{1,6}\s+(?:[A-Z][a-z]+\s){1,3}(?:St|Street|Ave|Avenue|Rd|Road|Dr|Drive|Ln|Lane|Blvd|Ct|Court|Way|Pl)\b\.?"#,
            with: "[ADDRESS]", label: "addresses")

    // People's names, found with Apple's on-device NaturalLanguage tagger
    let tagger = NLTagger(tagSchemes: [.nameType])
    tagger.string = text
    var names = Set<String>()
    tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                         options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
      if tag == .personalName { names.insert(String(text[range])) }
      return true
    }
    for name in names.sorted(by: { $0.count > $1.count }) where name.count > 2 {
      text = text.replacingOccurrences(of: name, with: "[NAME]")
    }
    if !names.isEmpty { hidden["names"] = names.count }

    return Redaction(text: text, hidden: hidden)
  }
}

enum LetterReader {
  /// Reads text from a photo of a letter with Apple's Vision framework, entirely on-device.
  static func text(from image: UIImage) async throws -> String {
    guard let cg = image.cgImage else { return "" }
    return try await withCheckedThrowingContinuation { cont in
      let request = VNRecognizeTextRequest { req, err in
        if let err { cont.resume(throwing: err); return }
        let lines = (req.results as? [VNRecognizedTextObservation] ?? [])
          .compactMap { $0.topCandidates(1).first?.string }
        cont.resume(returning: lines.joined(separator: "\n"))
      }
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      do { try VNImageRequestHandler(cgImage: cg).perform([request]) } catch { cont.resume(throwing: error) }
    }
  }
}
