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
    let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
      .filter { ["jpg", "jpeg", "png", "heic", "txt"].contains(($0 as NSString).pathExtension.lowercased()) }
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
        } else {
          guard let img = UIImage(contentsOfFile: path) else { throw HarnessError.unreadable }
          text = try await LetterReader.text(from: img)
          record["ocrChars"] = text.count
          record["ocrHead"] = String(text.prefix(80))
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
