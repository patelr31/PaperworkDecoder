import AVFoundation
import Observation

/// Reads results aloud with the on-device speech synthesizer (no network).
@MainActor
@Observable
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
  private let synth = AVSpeechSynthesizer()
  private(set) var speaking = false

  override init() {
    super.init()
    synth.delegate = self
  }

  func toggle(_ text: String) {
    if speaking { stop(); return }
    let u = AVSpeechUtterance(string: text)
    u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
    u.voice = AVSpeechSynthesisVoice(language: "en-US")
    speaking = true
    synth.speak(u)
  }

  func stop() {
    if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    speaking = false
  }

  nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
    Task { @MainActor in self.speaking = false }
  }
}
