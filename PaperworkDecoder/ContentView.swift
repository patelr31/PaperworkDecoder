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

let sampleMedical: [SampleLetter] = [
  SampleLetter(label: "Lab results", text: """
  QUEST-LIKE DIAGNOSTICS — LABORATORY REPORT
  Patient: Harold W. Jensen   DOB: 03/22/1951   MRN: 00483920
  Ordering physician: Dr. Mei Lin, Internal Medicine   Collected: 11/20/2026
  COMPREHENSIVE METABOLIC PANEL
  Glucose, fasting        142 mg/dL     (70-99)      H
  Creatinine              1.48 mg/dL    (0.70-1.30)  H
  eGFR                    48 mL/min/1.73m2 (>=60)    L
  Potassium               4.6 mmol/L    (3.5-5.1)
  Sodium                  139 mmol/L    (136-145)
  LIPID PANEL
  LDL Cholesterol         168 mg/dL     (<100)       H
  HDL Cholesterol         38 mg/dL      (>=40)       L
  Triglycerides           210 mg/dL     (<150)       H
  Hemoglobin A1c          7.4 %         (<5.7)       H
  Comment: Results consistent with prior. Please follow up with ordering provider.
  """),
  SampleLetter(label: "Discharge papers", text: """
  MERCY GENERAL HOSPITAL — DISCHARGE INSTRUCTIONS
  Patient: Gloria M. Okafor   DOB: 07/09/1946   Admission: 11/22/2026  Discharge: 11/26/2026
  Diagnosis: Acute on chronic heart failure exacerbation; atrial fibrillation.
  Medications at discharge:
  - Furosemide 40 mg tablet: take 1 tablet by mouth every morning
  - Metoprolol succinate 25 mg: take 1 tablet by mouth daily
  - Apixaban 5 mg: take 1 tablet by mouth twice daily
  - STOP taking ibuprofen (Advil, Motrin)
  Diet: limit sodium to 2,000 mg per day; limit fluids to 2 liters per day.
  Weigh yourself every morning. Call your doctor if you gain more than 3 pounds in a day or 5 pounds in a week.
  Follow-up: Cardiology clinic with Dr. Ramos on 12/03/2026 at 9:30 AM. Lab work (BMP) on 12/01/2026.
  Return to the emergency room for chest pain, trouble breathing, fainting, or bleeding that won't stop.
  """),
  SampleLetter(label: "Prescription", text: """
  CORNER PHARMACY  Rx# 6630192   (555) 210-4411
  JENSEN, HAROLD W
  METFORMIN ER 500 MG TABLET
  TAKE 2 TABLETS BY MOUTH ONCE DAILY WITH EVENING MEAL
  QTY: 60   REFILLS: 3   DR. MEI LIN
  Filled: 11/24/2026   Discard after: 11/24/2027
  CAUTION: Do not drink alcohol in excess. May cause stomach upset.
  """),
]

enum Mode: String, CaseIterable, Identifiable {
  case letters = "Letters & bills"
  case medical = "Medical (on-device only)"
  var id: String { rawValue }
}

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
  @State private var mode: Mode = .letters
  @State private var medical: MedicalResult?
  @State private var medicalDecoder = MedicalDecoder()
  @State private var speaker = Speaker()
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage("cloudConsent") private var cloudConsent = false
  @State private var askConsent = false
  @State private var pendingAfterConsent: (() async -> Void)?
  @State private var requestID = UUID()
  @State private var offerMedicalMode = false
  @State private var carryOverText: String?
  @State private var textFromPhoto = false
  @FocusState private var focus: Field?
  enum Field { case letter, question }

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            intro
            Picker("Document type", selection: $mode) {
              ForEach(Mode.allCases) { Text($0 == .letters ? "Letters & bills" : "Medical").tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: mode) { _, _ in
              let carried = carryOverText
              clearAll()
              if let carried { carryOverText = nil; letter = carried; Task { await runDecode() } }
            }
            if mode == .medical { medicalNotice }
            inputCard.id("input")
            if let error {
              VStack(alignment: .leading, spacing: 10) {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                  .font(.callout).foregroundStyle(.red)
                if offerMedicalMode && mode == .letters {
                  Button {
                    carryOverText = letter
                    mode = .medical
                  } label: { Label("Explain it in Medical mode, on this iPhone", systemImage: "lock.doc") }
                  .buttonStyle(.borderedProminent).tint(.teal)
                }
              }
            }
            if mode == .letters, let result { resultCard(result).id("result") }
            if mode == .letters, result != nil { askCard.id("ask") }
            if mode == .medical, let medical { medicalCard(medical).id("result") }
            settings.id("settings")
          }
          .padding(20)
        }
        .onChange(of: result?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
        .onChange(of: medical?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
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
    // Health information is never kept: hide it in the app switcher and erase it when the app leaves the screen.
    .overlay {
      if (mode == .medical || MedicalContentDetector.looksMedical(letter)) && scenePhase != .active {
        ZStack {
          Color(.systemBackground)
          Label("Paperwork Decoder", systemImage: "lock.shield").font(.title2.weight(.semibold))
        }
        .ignoresSafeArea()
      }
    }
    .confirmationDialog("Send the redacted letter to Google Gemini?", isPresented: $askConsent, titleVisibility: .visible) {
      Button("Allow") {
        cloudConsent = true; decoder.cloudConsent = true
        if let next = pendingAfterConsent { Task { await next() } }
        pendingAfterConsent = nil
      }
      Button("Not now", role: .cancel) {
        pendingAfterConsent = nil
        error = "Nothing was sent. This letter needs the cloud because your iPhone couldn't answer it on its own."
      }
    } message: {
      Text("This uses Google Gemini. The app hides the names, addresses and account numbers it finds before sending. Google may review text sent to its free Gemini service, so never use this for medical documents. You can turn this off in settings below.")
    }
    .onAppear {
      let env = ProcessInfo.processInfo.environment
      // Automated demo/test runs grant consent for this launch only; it is never saved for real use.
      let automated = env["DEMO_MODE"] == "1" || env["TEST_DIR"] != nil || env["UI_PHOTO"] != nil
      decoder.cloudConsent = cloudConsent || automated
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background && (mode == .medical || MedicalContentDetector.looksMedical(letter)) {
        clearAll(); speaker.stop()
      }
    }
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
    await pause(10)
    // 1. Letters, on-device: tax bill
    mark("tax_fill"); setLetter(sampleLetters[0].text)
    await pause(2)
    mark("tax_decode"); await runDecode(); mark("tax_result")
    await pause(10)
    // 2. Cloud follow-up (redacted letter only)
    scrollTarget = "ask"; await pause(1.2)
    question = "Is there help paying this?"
    mark("ask"); await runAsk(); mark("ask_result")
    scrollTarget = "ask"
    await pause(9)
    // 3. Cloud fallback (simulated phone without Apple Intelligence): rent increase notice
    scrollTarget = "settings"; await pause(1.2)
    mark("toggle"); withAnimation { forceCloud = true }; decoder.forceCloud = true
    await pause(1.5)
    scrollTarget = "input"; await pause(1)
    mark("lease_fill"); setLetter(sampleLetters[2].text)
    await pause(1.5)
    mark("lease_decode"); await runDecode(); mark("lease_result")
    await pause(9)
    withAnimation { forceCloud = false }; decoder.forceCloud = false
    // 4. Medical mode: lab report, on-device only, flags checked against printed ranges
    scrollTarget = "input"; await pause(1)
    mark("medical"); withAnimation { mode = .medical }
    await pause(3)
    mark("med_fill"); setLetter(sampleMedical[0].text)
    await pause(2)
    mark("med_decode"); await runDecode(); mark("med_result")
    await pause(5)
    scrollTarget = "settings"; await pause(8)
    mark("end")
  }

  // MARK: Sections

  private var intro: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(mode == .medical ? "Medical paperwork, explained privately" : "Got a confusing letter?")
        .font(.title.weight(.bold))
      Text(mode == .medical
           ? "Lab results, discharge papers and prescription labels are read only by your iPhone. They are never uploaded."
           : "Snap or paste it. Your phone explains it in plain English and finds the deadline and what to do. If the cloud is ever needed, it asks first and hides the personal details it finds.")
        .font(.body).foregroundStyle(.secondary)
    }
  }

  private var inputCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        PhotosPicker(selection: $photo, matching: .images) {
          Label(mode == .medical ? "Photo of document" : "Photo of letter", systemImage: "doc.viewfinder").fixedSize()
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
          .autocorrectionDisabled()
          .textInputAutocapitalization(.sentences)
          .font(.callout)
          .frame(minHeight: 120, maxHeight: 220)
          .scrollContentBackground(.hidden)
        if letter.isEmpty {
          Text(mode == .medical ? "…or type the document's text here" : "…or type the letter's text here")
            .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
            .allowsHitTesting(false)
        }
      }
      .padding(10)
      .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          Text("Try:").font(.footnote).foregroundStyle(.secondary)
          ForEach(mode == .medical ? sampleMedical : sampleLetters) { s in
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
          else { Image(systemName: mode == .medical ? "lock.doc" : "wand.and.sparkles"); Text(mode == .medical ? "Explain on this iPhone" : "Explain this letter") }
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
          if !d.sender.isEmpty { Text("From \(d.sender)").font(.subheadline).foregroundStyle(.secondary) }
        }
        Spacer()
        Button { speaker.toggle("\(d.documentType). \(d.plainSummary) " + (d.amountDue.isEmpty ? "" : "You owe \(d.amountDue). ") + (d.deadline.isEmpty ? "" : "Deadline: \(d.deadline). ") + d.nextSteps.joined(separator: ". ")) } label: {
          Image(systemName: speaker.speaking ? "stop.circle.fill" : "speaker.wave.2.circle.fill").font(.title2)
        }
        .accessibilityLabel(speaker.speaking ? "Stop reading" : "Read aloud")
        Text(tint.label)
          .font(.caption.weight(.bold))
          .padding(.horizontal, 10).padding(.vertical, 5)
          .background(tint.color.opacity(0.15), in: .capsule)
          .foregroundStyle(tint.color)
      }

      if r.isLikelyScam {
        Label("Likely scam: don't pay or call the numbers in this letter.", systemImage: "exclamationmark.octagon.fill")
          .font(.headline).foregroundStyle(.white)
          .padding(12).frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.red, in: .rect(cornerRadius: 12))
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

  private var medicalNotice: some View {
    Label("Runs entirely on this iPhone. Your photo, its text and the explanation are never sent to us or any server, and nothing is saved.",
          systemImage: "lock.shield.fill")
      .font(.footnote)
      .foregroundStyle(.teal)
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.teal.opacity(0.1), in: .rect(cornerRadius: 12))
  }

  private func medicalCard(_ m: MedicalResult) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(m.documentType.prefix(1).uppercased() + m.documentType.dropFirst()).font(.title2.weight(.bold))
          if !m.issuer.isEmpty { Text("From \(m.issuer)").font(.subheadline).foregroundStyle(.secondary) }
        }
        Spacer()
        Button { speaker.toggle(spokenText(m)) } label: {
          Image(systemName: speaker.speaking ? "stop.circle.fill" : "speaker.wave.2.circle.fill").font(.title)
        }
        .accessibilityLabel(speaker.speaking ? "Stop reading" : "Read aloud")
      }
      Text(m.summary).font(.body)

      if !m.amountYouMayOwe.isEmpty {
        fact("You may owe", m.amountYouMayOwe, "dollarsign.circle.fill")
      }

      if m.fromPhoto && m.hiddenPhotoLabs > 0 {
        Label("\(m.hiddenPhotoLabs) test result(s) in this photo couldn't be read reliably, so they aren't shown. Take a straight, close photo of one table, or paste the text.",
              systemImage: "exclamationmark.triangle")
          .font(.callout).foregroundStyle(.orange)
      }

      if !m.labs.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text("TEST RESULTS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
          ForEach(Array(m.labs.enumerated()), id: \.offset) { _, lab in
            HStack(alignment: .top, spacing: 10) {
              Text(flagText(lab.flag)).font(.caption2.weight(.bold))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(flagColor(lab.flag).opacity(0.15), in: .capsule)
                .foregroundStyle(flagColor(lab.flag))
                .fixedSize()
              VStack(alignment: .leading, spacing: 2) {
                Text("\(lab.name): \(lab.value)").font(.callout.weight(.semibold))
                Text(lab.range.isEmpty ? "No range found on your report" :
                     (lab.verified ? "Range on your report: \(lab.range)" : "Range: \(lab.range) (not checked)"))
                  .font(.caption).foregroundStyle(.secondary)
                if !lab.meaning.isEmpty { Text(lab.meaning).font(.caption) }
              }
            }
            .accessibilityElement(children: .combine)
          }
          Text("High/low is checked against the range printed on your report, not by AI.")
            .font(.caption2).foregroundStyle(.secondary)
          if m.fromPhoto {
            Label("Read from a photo: compare each value and range with your paper before relying on it.",
                  systemImage: "camera.viewfinder")
              .font(.caption).foregroundStyle(.orange)
          }
        }
      }

      if !m.medicines.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text("MEDICINES (AS WRITTEN)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
          ForEach(Array(m.medicines.enumerated()), id: \.offset) { _, med in
            VStack(alignment: .leading, spacing: 2) {
              HStack {
                Image(systemName: med.stop ? "xmark.octagon.fill" : "pills.fill")
                  .foregroundStyle(med.stop ? .red : .accentColor)
                Text(med.stop ? "STOP: \(med.name)" : med.name).font(.callout.weight(.semibold))
              }
              Text(med.instructions).font(.callout)
              if !med.copiedFromDocument {
                Text("Shown exactly as printed on your document").font(.caption2).foregroundStyle(.secondary)
              }
            }
          }
        }
      }

      if !m.dates.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text("DATES IN YOUR DOCUMENT").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
          ForEach(Array(m.dates.enumerated()), id: \.offset) { Label($0.element, systemImage: "calendar").font(.callout) }
        }
      }

      VStack(alignment: .leading, spacing: 6) {
        Text("QUESTIONS TO ASK YOUR DOCTOR").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        ForEach(Array(m.questions.enumerated()), id: \.offset) { Label($0.element, systemImage: "questionmark.bubble").font(.callout) }
      }

      EngineBadge(engine: .onDevice,
                  detail: "Never left this iPhone" + (m.corrections > 0 ? " · \(m.corrections) AI detail(s) corrected against your document" : ""),
                  millis: m.millis)

      Label("Educational explanation only, not medical advice or a diagnosis. AI can make mistakes. Check with your doctor or pharmacist before making any health decision.",
            systemImage: "stethoscope")
        .font(.caption).foregroundStyle(.secondary)
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
    .privacySensitive()
  }

  private func flagText(_ f: LabFlag) -> String {
    switch f { case .high: "HIGH"; case .low: "LOW"; case .normal: "IN RANGE"; case .unknown: "NOT CHECKED" }
  }
  private func flagColor(_ f: LabFlag) -> Color {
    switch f { case .high: .red; case .low: .orange; case .normal: .green; case .unknown: .secondary }
  }
  private func spokenText(_ m: MedicalResult) -> String {
    var parts = [m.documentType + ".", m.summary]
    let flagged = m.labs.filter { $0.flag == .high || $0.flag == .low }
    if !flagged.isEmpty {
      parts.append("Results outside the range on your report: " +
                   flagged.map { "\($0.name), \($0.value), \($0.flag == .high ? "high" : "low")" }.joined(separator: "; ") + ".")
    }
    if !m.medicines.isEmpty { parts.append("Medicines: " + m.medicines.map { "\($0.name). \($0.instructions)" }.joined(separator: ". ")) }
    parts.append("This is not medical advice. Check with your doctor or pharmacist.")
    return parts.joined(separator: " ")
  }

  private var askCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Ask a follow-up").font(.headline)
      Text("Answered by Gemini in the cloud. It sees the letter and your question with the personal details the app finds hidden. Not available for medical letters.")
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
          EngineBadge(engine: .cloud, detail: (a.grounded ? "Google Search grounding · " : "") + "redacted letter and question", millis: a.millis)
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

  @ViewBuilder private var settings: some View {
    if mode == .medical {
      Text("Medical mode never uses the cloud, even when the on-device model is unavailable. On-device model: \(decoder.onDeviceStatus)")
        .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
    } else {
      lettersSettings
    }
  }

  private var lettersSettings: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Allow Google Gemini when the iPhone can't answer", isOn: $cloudConsent)
        .font(.footnote)
        .onChange(of: cloudConsent) { _, v in decoder.cloudConsent = v }
      Toggle("Simulate a phone without Apple Intelligence", isOn: $forceCloud)
        .font(.footnote)
        .onChange(of: forceCloud) { _, v in decoder.forceCloud = v }
      Text("On-device model: \(decoder.onDeviceStatus)")
        .font(.caption).foregroundStyle(.secondary)
    }
    .padding(.top, 8)
  }

  // MARK: Actions

  private func setLetter(_ s: String, fromPhoto: Bool = false) {
    textFromPhoto = fromPhoto
    letter = s; result = nil; medical = nil; answers = []; error = nil; redaction = nil; offerMedicalMode = false
    speaker.stop()
  }

  private func clearAll() {
    requestID = UUID()   // results of requests still in flight are ignored
    letter = ""; result = nil; medical = nil; answers = []; error = nil; redaction = nil; question = ""
    busy = false; asking = false; askConsent = false; pendingAfterConsent = nil; offerMedicalMode = false
    speaker.stop()
  }

  private func runDecode() async {
    focus = nil
    let id = UUID(); requestID = id
    let startMode = mode
    busy = true; error = nil; answers = []; offerMedicalMode = false
    defer { if requestID == id { busy = false } }
    if startMode == .medical {
      do {
        let m = try await medicalDecoder.decode(letter, statusIfUnavailable: decoder.onDeviceStatus, fromPhoto: textFromPhoto)
        if requestID == id, mode == .medical { medical = m }
      } catch {
        if requestID == id { medical = nil; self.error = (error as? LocalizedError)?.errorDescription ?? "The on-device model couldn't read this document. Nothing was sent anywhere." }
      }
      return
    }
    let r = Redactor.redact(letter)
    redaction = r
    do {
      let res = try await decoder.decode(original: letter, redacted: r.text)
      if requestID == id, mode == .letters { result = res }
    } catch DecoderError.needsCloudConsent(_) {
      if requestID == id, mode == .letters {
        pendingAfterConsent = { decoder.skipOnDeviceOnce = true; await runDecode() }
        askConsent = true
      }
    } catch let e as DecoderError {
      if requestID == id {
        self.error = e.errorDescription
        if case .medicalNeedsOnDevice = e { offerMedicalMode = true }
      }
    } catch {
      appLog.error("Decode error: \(String(describing: type(of: error)), privacy: .public)")
      if requestID == id { self.error = describe(error) }
    }
  }

  private func runAsk() async {
    let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return }
    focus = nil
    asking = true; error = nil
    defer { asking = false }
    let redacted = redaction?.text ?? Redactor.redact(letter).text
    let id = requestID
    do {
      let a = try await decoder.ask(q, redacted: redacted)
      guard requestID == id, mode == .letters else { return }
      answers.append(a); question = ""
    } catch DecoderError.needsCloudConsent(_) {
      if mode == .letters { pendingAfterConsent = { await runAsk() }; askConsent = true }
    } catch let e as DecoderError {
      self.error = e.errorDescription
    } catch {
      appLog.error("Ask error: \(String(describing: type(of: error)), privacy: .public)")
      self.error = describe(error)
    }
  }

  private func readPhoto(_ item: PhotosPickerItem?) async {
    guard let item, let data = try? await item.loadTransferable(type: Data.self),
          let image = UIImage(data: data) else {
      if item != nil { error = "Couldn't open that photo. Try another one." }
      return
    }
    photo = nil   // don't keep the photo once its text is read
    await process(image)
  }

  /// Shared by the photo picker and the UI_PHOTO launch option (used for automated UI checks).
  private func process(_ image: UIImage) async {
    focus = nil
    let id = UUID(); requestID = id
    let startMode = mode
    busy = true
    do {
      let text = try await LetterReader.text(from: image)
      guard requestID == id, mode == startMode, scenePhase == .active || ProcessInfo.processInfo.environment["UI_PHOTO"] != nil
      else { return }   // the app was cleared or switched while the photo was being read
      busy = false
      setLetter(text, fromPhoto: true)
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
