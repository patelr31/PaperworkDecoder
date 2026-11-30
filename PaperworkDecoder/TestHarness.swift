#if DEBUG
import Foundation
import UIKit

/// Runs every .jpg/.png/.txt in `TEST_DIR` through the real pipeline (OCR → redaction → decode) and
/// logs one JSON line per input. Used for automated self-review in the simulator:
///   SIMCTL_CHILD_TEST_DIR=/path/to/inputs xcrun simctl launch <device> dev.paperworkdecoder.app
/// Set TEST_FORCE_CLOUD=1 to force the Gemini path.
@MainActor
enum TestHarness {
  static func runIfRequested() async {
    let env = ProcessInfo.processInfo.environment
    guard let dir = env["TEST_DIR"] else { return }
    let run = env["TEST_RUN"] ?? "0"
    let decoder = Decoder()
    decoder.forceCloud = env["TEST_FORCE_CLOUD"] == "1"
    decoder.cloudConsent = env["TEST_NO_CONSENT"] != "1"
    let medicalMode = env["TEST_MODE"] == "medical"
    let medicalDecoder = MedicalDecoder()
    let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
      .filter { ["jpg", "jpeg", "png", "heic", "txt", "pdf", "rtf"].contains(($0 as NSString).pathExtension.lowercased()) }
      .sorted()
    appLog.notice("TEST[\(run, privacy: .public)] begin \(files.count, privacy: .public) files forceCloud=\(decoder.forceCloud, privacy: .public)")
    for name in files {
      let path = (dir as NSString).appendingPathComponent(name)
      var record: [String: Any] = ["file": name]
      let started = Date()
      do {
        let text: String
        if name.lowercased().hasSuffix(".txt") {
          text = try String(contentsOfFile: path, encoding: .utf8)
        } else if name.lowercased().hasSuffix(".pdf") || name.lowercased().hasSuffix(".rtf") {
          let r = try await DocumentReader.read(URL(fileURLWithPath: path))
          text = r.text
          record["ocrChars"] = text.count
          record["usedOCR"] = r.usedOCR
          record["pages"] = "\(r.pagesRead)/\(r.totalPages)"
        } else {
          guard let img = UIImage(contentsOfFile: path) else { throw HarnessError.unreadable }
          text = try await LetterReader.text(from: img)
          record["ocrChars"] = text.count
          record["ocrHead"] = String(text.prefix(80))
        }
        if env["TEST_MODE"] == "auto" {
          appLog.notice("TEST[\(run, privacy: .public)] item \(name, privacy: .public) :: DETECTED \(DocumentKind.detect(text).shortName, privacy: .public)")
          appLog.notice("TEST[\(run, privacy: .public)] result {\"file\":\"\(name, privacy: .public)\"}")
          continue
        }
        if env["TEST_MODE"] == "bills" {
          guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HarnessError.noText }
          let b = try await BillDecoder().decode(text, statusIfUnavailable: decoder.onDeviceStatus,
                                                 fromPhoto: !name.lowercased().hasSuffix(".txt"))
          let math: String
          switch b.mathCheck { case .addsUp: math = "adds up"; case .doesNotAddUp(let e): math = "MISMATCH expected \(e)"; case .notEnoughInfo: math = "n/a" }
          let items = ["type: \(b.documentType)", "notABill: \(b.isNotABill)", "billed: \(b.totalBilled)", "paid: \(b.insurancePaid)",
                       "adjust: \(b.adjustments)", "owes: \(b.patientOwes)", "due: \(b.dueDate)", "math: \(math)",
                       "denial: \(b.denialReason)", "appealBy: \(b.appealDeadline)",
                       "duplicates: \(b.lines.filter(\.possibleDuplicate).map(\.description))",
                       "lookups: \(b.lookups)", "steps: \(b.nextSteps)", "corrections: \(b.corrections)",
                       "seconds: \(Int(Date().timeIntervalSince(started)))"]
          for item in items { appLog.notice("TEST[\(run, privacy: .public)] item \(name, privacy: .public) :: \(item, privacy: .public)") }
          appLog.notice("TEST[\(run, privacy: .public)] result {\"file\":\"\(name, privacy: .public)\",\"mode\":\"bills\"}")
          continue
        }
        if medicalMode {
          guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HarnessError.noText }
          let m = try await medicalDecoder.decode(text, statusIfUnavailable: decoder.onDeviceStatus,
                                                  fromPhoto: !name.lowercased().hasSuffix(".txt") && !name.lowercased().hasSuffix(".pdf"))
          record["mode"] = "medical"
          record["documentType"] = m.documentType
          record["summary"] = m.summary
          record["labs"] = m.labs.map { "\($0.name)=\($0.value) [\($0.range)] \($0.flag.rawValue)\($0.verified ? "" : " UNVERIFIED")" }
          record["medicines"] = m.medicines.map { "\($0.stop ? "STOP " : "")\($0.name) :: \($0.instructions)\($0.copiedFromDocument ? "" : " [ORIGINAL LINE]")" }
          record["dates"] = m.dates
          record["questions"] = m.questions
          record["corrections"] = m.corrections
          record["hiddenPhotoLabs"] = m.hiddenPhotoLabs
          for item in (record["labs"] as? [String] ?? []) + (record["medicines"] as? [String] ?? []) + m.dates.map({ "DATE " + $0 }) {
            appLog.notice("TEST[\(run, privacy: .public)] item \(name, privacy: .public) :: \(item, privacy: .public)")
          }
          record["seconds"] = (Date().timeIntervalSince(started) * 10).rounded() / 10
          let data = (try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])) ?? Data()
          appLog.notice("TEST[\(run, privacy: .public)] result \(String(decoding: data, as: UTF8.self), privacy: .public)")
          continue
        }
        let red = Redactor.redact(text)
        record["redaction"] = red.summary
        for (i, chunk) in stride(from: 0, to: min(red.text.count, 900), by: 300).enumerated() {
          let a = red.text.index(red.text.startIndex, offsetBy: chunk)
          let b = red.text.index(a, offsetBy: min(300, red.text.count - chunk))
          appLog.notice("TEST[\(run, privacy: .public)] redacted \(name, privacy: .public)#\(i, privacy: .public) \(String(red.text[a..<b]), privacy: .public)")
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HarnessError.noText }
        let r = try await decoder.decode(original: text, redacted: red.text)
        let d = r.decoded
        record["engine"] = r.engine == .onDevice ? "onDevice" : "cloud"
        record["reason"] = r.reason
        if let e = r.onDeviceError { record["onDeviceError"] = String(e.prefix(300)) }
        record["documentType"] = d.documentType
        record["sender"] = d.sender
        record["summary"] = d.plainSummary
        record["amountDue"] = d.amountDue
        record["deadline"] = d.deadline
        record["nextSteps"] = d.nextSteps
        record["ifIgnored"] = d.ifIgnored
        record["urgency"] = d.urgency.rawValue
        if env["TEST_ASK"] == "1" {
          let a = try await decoder.ask("What should I do first?", redacted: red.text)
          record["askGrounded"] = a.grounded
          record["askAnswer"] = String(a.text.prefix(220))
        }
      } catch {
        record["error"] = String(describing: error)
      }
      record["seconds"] = (Date().timeIntervalSince(started) * 10).rounded() / 10
      let data = (try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])) ?? Data()
      appLog.notice("TEST[\(run, privacy: .public)] result \(String(decoding: data, as: UTF8.self), privacy: .public)")
    }
    appLog.notice("TEST[\(run, privacy: .public)] done")
  }

  enum HarnessError: Error { case unreadable, noText }
}

#else
@MainActor enum TestHarness { static func runIfRequested() async {} }
#endif
