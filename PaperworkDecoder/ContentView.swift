import SwiftUI
import PhotosUI
import os

let appLog = Logger(subsystem: "dev.paperworkdecoder", category: "app")

struct SampleLetter: Identifiable {
  let id = UUID()
  let label: String
  let text: String
}

let sampleLetters: [SampleLetter] = [
  SampleLetter(label: "Tax bill", text: """
  COUNTY OF MAPLE — OFFICE OF THE TREASURER-TAX COLLECTOR
  2026-2027 SECURED PROPERTY TAX STATEMENT — SECOND INSTALLMENT

  Owner: Maria L. Gonzalez
  Property address: 4821 Willow Creek Dr, Maple, CA
  Parcel No. 052-1184-0937   Account # 7719204

  Your second installment of $1,284.00 is due February 1, 2027 and becomes delinquent if not \
  received by 5:00 PM on April 10, 2027. A 10% penalty ($128.40) plus a $20.00 cost will be added \
  to delinquent payments. Pay online at the Treasurer's website, by phone at (555) 201-4400, or mail \
  the enclosed stub with your check payable to Maple County Tax Collector.
  """),
  SampleLetter(label: "Insurance denial", text: """
  Blue Ridge Health Plan — Explanation of Benefits / Notice of Adverse Benefit Determination

  Member: James T. Whitaker   Member ID: BRH4471029384   Claim # 2026-118874-01
  Provider: Riverside Imaging Center   Date of service: 10/14/2026
  Service: MRI lumbar spine without contrast   Billed: $2,310.00   Plan paid: $0.00

  Reason: Prior authorization was not obtained before the service was performed (code PA-02). \
  You may be responsible for the billed amount. You have the right to appeal this decision within \
  180 days of the date of this notice (November 20, 2026). To appeal, submit a written request with \
  supporting medical records to Appeals Unit, PO Box 9900. Your provider may also request a \
  retroactive authorization. Questions: call Member Services at 1-800-555-0199.
  """),
  SampleLetter(label: "Lease notice", text: """
  NOTICE OF RENT INCREASE

  To: Priya Raman, Tenant, 220 Harbor Ln Apt 3B
  From: Crestview Property Management

  Pursuant to Civil Code Section 827, you are hereby notified that the monthly rent for the \
  above premises will increase from $1,850.00 to $2,035.00, effective February 1, 2027. All other \
  terms of your tenancy remain unchanged. This notice is provided at least 60 days prior to the \
  effective date. If you do not intend to remain, please provide written notice of intent to \
  vacate at least 30 days before the effective date.
  """),
]

struct ContentView: View {
  @State private var letter = ""
  @State private var decoder = Decoder()
  @State private var forceCloud = false
  @State private var result: DecodeResult?
  @State private var redaction: Redaction?
  @State private var answers: [Answer] = []
  @State private var question = ""
  @State private var busy = false
  @State private var asking = false
  @State private var error: String?
  @State private var photo: PhotosPickerItem?
  @State private var scrollTarget: String?
  @FocusState private var focus: Field?
  enum Field { case letter, question }

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            intro
            inputCard.id("input")
            if let error {
              Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(.red)
            }
            if let result { resultCard(result).id("result") }
            if result != nil { askCard.id("ask") }
            settings.id("settings")
          }
          .padding(20)
        }
        .onChange(of: result?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
        .onChange(of: scrollTarget) { _, t in
          guard let t else { return }
          withAnimation(.easeInOut(duration: 0.8)) { proxy.scrollTo(t, anchor: t == "ask" ? .bottom : .top) }
          scrollTarget = nil
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .background(Color(.systemGroupedBackground))
      .navigationTitle("Paperwork Decoder")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil } }
      }
    }
    .onChange(of: photo) { _, item in Task { await readPhoto(item) } }
    .task {
      if ProcessInfo.processInfo.environment["DEMO_MODE"] == "1" { await runDemo() }
      await TestHarness.runIfRequested()
      let env = ProcessInfo.processInfo.environment
      if let path = env["UI_PHOTO"], let img = UIImage(contentsOfFile: path) {
        await process(img)
        if let q = env["UI_ASK"] { scrollTarget = "ask"; question = q; await runAsk(); scrollTarget = "ask" }
      }
    }
  }

  // MARK: Scripted demo (DEMO_MODE=1) used to record the submission video

  private func mark(_ step: String) {
    appLog.notice("DEMO \(step, privacy: .public) \(Date().timeIntervalSince1970, privacy: .public)")
  }

  private func pause(_ seconds: Double) async {
    try? await Task.sleep(for: .seconds(seconds))
  }

  private func runDemo() async {
    mark("start")
    await pause(11)
    // 1. On-device: tax bill
    mark("tax_fill"); setLetter(sampleLetters[0].text)
    await pause(2.5)
    mark("tax_decode"); await runDecode(); mark("tax_result")
    await pause(11)
    // 2. Cloud follow-up with Google Search grounding
    scrollTarget = "ask"; await pause(1.5)
    question = "Is there help paying this?"
    mark("ask"); await runAsk(); mark("ask_result")
    scrollTarget = "ask"
    await pause(10)
    // 3. Force cloud fallback for the insurance letter
    scrollTarget = "settings"; await pause(1.2)
    mark("toggle"); withAnimation { forceCloud = true }; decoder.forceCloud = true
    await pause(2)
    scrollTarget = "input"; await pause(1)
    mark("ins_fill"); setLetter(sampleLetters[1].text)
    await pause(2)
    mark("ins_decode"); await runDecode(); mark("ins_result")
    await pause(12)
    // 4. Photo of a letter: on-device OCR
    scrollTarget = "input"; await pause(1)
    if let url = Bundle.main.url(forResource: "insurance-letter", withExtension: "jpg"),
       let img = UIImage(contentsOfFile: url.path) {
      mark("photo"); busy = true
      let text = (try? await LetterReader.text(from: img)) ?? ""
      busy = false
      setLetter(text)
      await pause(2.5)
      withAnimation { forceCloud = false }; decoder.forceCloud = false
      mark("photo_decode"); await runDecode(); mark("photo_result")
    }
    await pause(12)
    mark("end")
  }

  // MARK: Sections

  private var intro: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Got a confusing letter?")
        .font(.title.weight(.bold))
      Text("Snap or paste it. Your phone explains it in plain English, finds the deadline and what to do, without sending your personal details anywhere.")
        .font(.body).foregroundStyle(.secondary)
    }
  }

  private var inputCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        PhotosPicker(selection: $photo, matching: .images) {
          Label("Photo of letter", systemImage: "doc.viewfinder").fixedSize()
        }
        .buttonStyle(.bordered)
        Button {
          if let s = UIPasteboard.general.string { setLetter(s) }
        } label: { Label("Paste", systemImage: "doc.on.clipboard").fixedSize() }
          .buttonStyle(.bordered)
        Spacer(minLength: 0)
      }

      ZStack(alignment: .topLeading) {
        TextEditor(text: $letter)
          .focused($focus, equals: .letter)
          .font(.callout)
          .frame(minHeight: 120, maxHeight: 220)
          .scrollContentBackground(.hidden)
        if letter.isEmpty {
          Text("…or type the letter's text here")
            .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
            .allowsHitTesting(false)
        }
      }
      .padding(10)
      .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          Text("Try:").font(.footnote).foregroundStyle(.secondary)
          ForEach(sampleLetters) { s in
            Button(s.label) { setLetter(s.text) }
              .buttonStyle(.bordered).controlSize(.small)
          }
        }
      }

      Button {
        Task { await runDecode() }
      } label: {
        HStack {
          if busy { ProgressView().tint(.white); Text("Reading…") }
          else { Image(systemName: "wand.and.sparkles"); Text("Explain this letter") }
        }
        .font(.headline)
        .frame(maxWidth: .infinity, minHeight: 34)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      .disabled(letter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
    }
  }

  private func resultCard(_ r: DecodeResult) -> some View {
    let d = r.decoded
    let tint = UrgencyStyle(d.urgency)
    return VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(d.documentType.prefix(1).uppercased() + d.documentType.dropFirst()).font(.title2.weight(.bold))
          Text("From \(d.sender)").font(.subheadline).foregroundStyle(.secondary)
        }
        Spacer()
        Text(tint.label)
          .font(.caption.weight(.bold))
          .padding(.horizontal, 10).padding(.vertical, 5)
          .background(tint.color.opacity(0.15), in: .capsule)
          .foregroundStyle(tint.color)
      }

      Text(d.plainSummary).font(.body)

      if !d.amountDue.isEmpty || !d.deadline.isEmpty {
        HStack(spacing: 12) {
          if !d.amountDue.isEmpty { fact("You owe", d.amountDue, "dollarsign.circle.fill") }
          if !d.deadline.isEmpty {
            fact(r.isReceipt ? "Return by" : "Deadline", d.deadline,
                 r.isReceipt ? "arrow.uturn.backward.circle" : "calendar.badge.exclamationmark")
          }
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        Text("WHAT TO DO").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        ForEach(Array(d.nextSteps.enumerated()), id: \.offset) { i, step in
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(i + 1)").font(.caption.weight(.bold)).frame(width: 22, height: 22)
              .background(Color.accentColor.opacity(0.15), in: .circle)
            Text(step).font(.callout)
          }
        }
      }

      if !d.ifIgnored.isEmpty {
        Label(d.ifIgnored, systemImage: "exclamationmark.triangle")
          .font(.callout).foregroundStyle(.orange)
      }

      EngineBadge(engine: r.engine, detail: r.reason, millis: r.millis)
      if let redaction {
        Label(redaction.summary, systemImage: "eye.slash")
          .font(.caption).foregroundStyle(.secondary)
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
  }

  private func fact(_ title: String, _ value: String, _ icon: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(title, systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
      Text(value).font(.headline).minimumScaleFactor(0.7).lineLimit(2)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
  }

  private var askCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Ask a follow-up").font(.headline)
      Text("Answered by Gemini in the cloud. It only sees the letter with your personal details hidden.")
        .font(.footnote).foregroundStyle(.secondary)

      ForEach(Array(answers.enumerated()), id: \.offset) { _, a in
        VStack(alignment: .leading, spacing: 8) {
          Text(a.question).font(.callout.weight(.semibold))
          Text(a.text).font(.callout)
          ForEach(a.sources, id: \.self) { s in
            if let url = URL(string: s.url) {
              Link(destination: url) { Label(s.title, systemImage: "link").font(.footnote).lineLimit(1) }
            }
          }
          EngineBadge(engine: .cloud, detail: (a.grounded ? "Google Search grounding · " : "") + "redacted letter only", millis: a.millis)
        }
        .padding(12)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(result?.isReceipt == true
                  ? ["How do I return an item?", "Is this charge correct?", "Is there a warranty?"]
                  : ["Can I appeal or dispute this?", "Is there help paying this?", "Is this letter real?"], id: \.self) { q in
            Button(q) { question = q; Task { await runAsk() } }
              .buttonStyle(.bordered).controlSize(.small).disabled(asking)
          }
        }
      }
      HStack {
        TextField("Type a question…", text: $question)
          .focused($focus, equals: .question)
          .textFieldStyle(.roundedBorder)
          .onSubmit { Task { await runAsk() } }
        Button {
          Task { await runAsk() }
        } label: {
          if asking { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title2) }
        }
        .disabled(question.isEmpty || asking)
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
  }

  private var settings: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Simulate a phone without Apple Intelligence", isOn: $forceCloud)
        .font(.footnote)
        .onChange(of: forceCloud) { _, v in decoder.forceCloud = v }
      Text("On-device model: \(decoder.onDeviceStatus)")
        .font(.caption).foregroundStyle(.secondary)
    }
    .padding(.top, 8)
  }

  // MARK: Actions

  private func setLetter(_ s: String) {
    letter = s; result = nil; answers = []; error = nil; redaction = nil
  }

  private func runDecode() async {
    focus = nil
    busy = true; error = nil; answers = []
    defer { busy = false }
    let r = Redactor.redact(letter)
    redaction = r
    do { result = try await decoder.decode(original: letter, redacted: r.text) }
    catch { appLog.error("Decode error: \(String(reflecting: error), privacy: .public)"); self.error = describe(error) }
  }

  private func runAsk() async {
    let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return }
    focus = nil
    asking = true; error = nil
    defer { asking = false }
    let redacted = redaction?.text ?? Redactor.redact(letter).text
    do {
      let a = try await decoder.ask(q, redacted: redacted)
      answers.append(a); question = ""
    } catch { appLog.error("Ask error: \(String(reflecting: error), privacy: .public)"); self.error = describe(error) }
  }

  private func readPhoto(_ item: PhotosPickerItem?) async {
    guard let item, let data = try? await item.loadTransferable(type: Data.self),
          let image = UIImage(data: data) else {
      if item != nil { error = "Couldn't open that photo. Try another one." }
      return
    }
    await process(image)
  }

  /// Shared by the photo picker and the UI_PHOTO launch option (used for automated UI checks).
  private func process(_ image: UIImage) async {
    focus = nil
    busy = true
    do {
      let text = try await LetterReader.text(from: image)
      busy = false
      setLetter(text)
      if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        error = "No text found in that photo. Try a sharper photo of the whole page in good light."
      } else {
        await runDecode()
      }
    } catch { busy = false; self.error = "Couldn't read that photo." }
  }
}

/// Short, readable error text (the SDK's default description hides the cause).
func describe(_ error: Error) -> String {
  let text = String(describing: error)
  return text.count > 280 ? String(text.prefix(280)) + "…" : text
}

// MARK: - Components

struct UrgencyStyle {
  let label: String, color: Color
  init(_ u: Urgency) {
    switch u {
    case .actNow: (label, color) = ("ACT NOW", .red)
    case .soon: (label, color) = ("ACT SOON", .orange)
    case .justInfo: (label, color) = ("FYI", .green)
    }
  }
}

struct EngineBadge: View {
  let engine: Engine
  let detail: String
  let millis: Int
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Label(engine.rawValue, systemImage: engine == .onDevice ? "iphone" : "cloud")
        .font(.caption.weight(.semibold))
        .foregroundStyle(engine == .onDevice ? Color.teal : Color.indigo)
      Text("\(detail) · \(String(format: "%.1f", Double(millis) / 1000)) s")
        .font(.caption2).foregroundStyle(.secondary)
    }
    .padding(.horizontal, 10).padding(.vertical, 6)
    .background((engine == .onDevice ? Color.teal : Color.indigo).opacity(0.12), in: .rect(cornerRadius: 10))
  }
}

#Preview { ContentView() }
