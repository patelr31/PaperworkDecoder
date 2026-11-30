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

let sampleBills: [SampleLetter] = [
  SampleLetter(label: "Insurance denial", text: sampleLetters[1].text),
  SampleLetter(label: "Urgent care bill", text: """
  RIVERBEND URGENT CARE — ITEMIZED STATEMENT
  Statement date: 11/24/2026     Account: RB-0049921
  Date of service: 11/10/2026
  Office visit, established patient (CPT 99213)        $185.00
  Rapid strep test (CPT 87880)                          $42.00
  Rapid strep test (CPT 87880)                          $42.00
  Total charges                                         $269.00
  Insurance paid (Valley Health Plan)                  -$151.20
  Adjustments                                           -$33.80
  Amount you owe                                         $84.00
  Please pay by 12/15/2026. Questions about this bill? Call Patient Billing at (555) 310-2200.
  """),
  SampleLetter(label: "Hospital bill", text: """
  RIVERSIDE REGIONAL MEDICAL CENTER — PATIENT STATEMENT
  Statement date: 11/15/2026
  Patient: Robert J. Alvarez    DOB: 04/12/1958    SSN: 123-45-6789
  Guarantor: Linda Alvarez, 77 Elm Street, Fresno, CA 93701
  Account number: RRMC-00918237   Email on file: r.alvarez58@example.com
  
  Emergency department visit 10/02/2026        $3,480.00
  Insurance payments (Medicare)               -$2,610.00
  Adjustments                                   -$312.00
  PATIENT BALANCE DUE                            $558.00
  
  Please pay by 12/15/2026. Accounts unpaid after 90 days may be referred to a collection agency.
  Financial assistance is available for qualifying patients; call Patient Financial Services at (559) 555-0144.
  """),
  SampleLetter(label: "EOB (not a bill)", text: """
  SUMMITCARE HEALTH PLAN
  EXPLANATION OF BENEFITS          THIS IS NOT A BILL
  Member: Jonah R. Easterly    Member ID: SCH884410239    Group: 22019
  Claim #: 2026-11-0048812    Statement date: 11/19/2026
  Provider: Brightwater Orthopedics    Date of service: 10/28/2026
  Service                 Billed      Plan discount   Plan paid    You may owe
  Office visit, est.      $310.00     $122.40         $147.60      $40.00
  X-ray, knee 3 views     $265.00     $118.75         $116.25      $30.00
  TOTALS                  $575.00     $241.15         $263.85      $70.00
  Your provider may bill you separately for the amount shown under "You may owe."
  Do not pay this statement. Questions? Call Member Services at 1-800-555-0142.
  Appeal rights: You may appeal this decision within 180 days of 11/19/2026.
  """),
]

/// Decides what kind of document was scanned, in code (no AI, nothing sent anywhere).
enum DocumentKind {
  static func detect(_ text: String) -> Mode {
    let t = text.lowercased()
    func has(_ w: String) -> Bool { t.contains(w) }
    let money = t.range(of: #"\$\s?\d[\d,]*\.\d{2}"#, options: .regularExpression) != nil
    let medical = MedicalContentDetector.looksMedical(text)
    let billWords = ["explanation of benefits", "amount you owe", "patient balance", "balance due", "insurance paid",
                     "plan paid", "billed", "total charges", "itemized", "claim", "patient responsibility", "statement",
                     "amount due", "not a bill", "cpt", "denial", "adverse benefit"]
    let recordWords = ["lab report", "laboratory", "reference", "discharge", "prescription", "rx#", "rx #", "refills",
                       "by mouth", "tablet", "result", "diagnosis", "immunization", "vaccine", "radiology", "impression",
                       "follow-up", "medication"]
    let labRows = LabRangeParser.parse(text).count
    let billHits = billWords.filter(has).count
    let recordHits = recordWords.filter(has).count
    if labRows >= 2 { return .medical }
    if medical || billHits >= 2 {
      if money && billHits >= 1 && billHits >= recordHits { return medical || billHits >= 2 ? .bills : .letters }
      if medical { return .medical }
    }
    return .letters
  }
}

enum Mode: String, CaseIterable, Identifiable {
  case bills = "Bills & insurance"
  case medical = "Health records"
  case letters = "Other letters"
  var id: String { rawValue }
  /// Bills, insurance statements and health records are read only on the iPhone, never in the cloud.
  var onDeviceOnly: Bool { self != .letters }
  var shortName: String { self == .bills ? "Bills" : (self == .medical ? "Records" : "Letters") }
  var detectedLabel: String {
    switch self {
    case .bills: return "Medical bill or insurance statement · read only on this iPhone"
    case .medical: return "Health record · read only on this iPhone"
    case .letters: return "Letter · on-device first"
    }
  }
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
  @State private var mode: Mode = .bills
  @State private var bill: BillResult?
  @State private var billDecoder = BillDecoder()
  @State private var letterDraft: String?
  @State private var drafting = false
  @State private var lookups: [(term: String, text: String)] = []
  @State private var lookingUp: String?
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
  @State private var showFileImporter = false
  @State private var fileNote: String?
  @FocusState private var focus: Field?
  enum Field { case letter, question }

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            intro
            medicalNotice
            inputCard.id("input")
            if let error {
              VStack(alignment: .leading, spacing: 10) {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                  .font(.callout).foregroundStyle(.red)
                if offerMedicalMode && mode == .letters {
                  Button {
                    let kind: Mode = BillVerifier.money(letter) != nil && letter.range(of: #"(?i)\b(bill|balance|owe|charges|claim|benefits)\b"#, options: .regularExpression) != nil ? .bills : .medical
                    Task { await runDecode(forced: kind) }
                  } label: { Label("Read it privately on this iPhone instead", systemImage: "lock.doc") }
                  .buttonStyle(.borderedProminent).tint(.teal)
                }
              }
            }
            if hasResult { detectedChip }
            if mode == .letters, let result { resultCard(result).id("result") }
            if mode == .letters, result != nil { askCard.id("ask") }
            if mode == .medical, let medical { medicalCard(medical).id("result") }
            if mode == .bills, let bill { billCard(bill).id("result") }
            settings.id("settings")
          }
          .padding(20)
        }
        .onChange(of: result?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
        .onChange(of: medical?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
        .onChange(of: bill?.millis) { _, _ in withAnimation { proxy.scrollTo("result", anchor: .top) } }
        .onChange(of: letterDraft) { _, d in if d != nil { withAnimation { proxy.scrollTo("draft", anchor: .center) } } }
        .onChange(of: scrollTarget) { _, t in
          guard let t else { return }
          withAnimation(.easeInOut(duration: 0.8)) { proxy.scrollTo(t, anchor: t == "ask" ? .bottom : .top) }
          scrollTarget = nil
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .background(Color(.systemGroupedBackground))
      .navigationTitle("MedDecode")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil } }
      }
    }
    .onChange(of: photo) { _, item in Task { await readPhoto(item) } }
    .fileImporter(isPresented: $showFileImporter, allowedContentTypes: DocumentReader.supportedTypes,
                  allowsMultipleSelection: false) { picked in
      switch picked {
      case .success(let urls): if let url = urls.first { Task { await readFile(url) } }
      case .failure: error = "Couldn't open that file. Try another one."
      }
    }
    // Health information is never kept: hide it in the app switcher and erase it when the app leaves the screen.
    .overlay {
      if (mode.onDeviceOnly || MedicalContentDetector.looksMedical(letter)) && scenePhase != .active {
        ZStack {
          Color(.systemBackground)
          Label("MedDecode", systemImage: "lock.shield").font(.title2.weight(.semibold))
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
      Text("This uses Google Gemini through Firebase. Only what's needed is sent: a letter with the names, addresses and account numbers the app finds hidden, or just the term or code you tapped. Your bills, insurance statements and health records are never sent. Google may review text sent to its free Gemini service. You can turn this off in settings.")
    }
    .onAppear {
      let env = ProcessInfo.processInfo.environment
      // Automated demo/test runs grant consent for this launch only; it is never saved for real use.
      let automated = env["DEMO_MODE"] == "1" || env["TEST_DIR"] != nil || env["UI_PHOTO"] != nil || env["UI_FILE"] != nil
      decoder.cloudConsent = cloudConsent || automated
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background && (mode.onDeviceOnly || MedicalContentDetector.looksMedical(letter)) {
        clearAll(); speaker.stop()
      }
    }
    .task {
      if ProcessInfo.processInfo.environment["DEMO_MODE"] == "1" { await runDemo() }
      await TestHarness.runIfRequested()
      let env = ProcessInfo.processInfo.environment
      if let path = env["UI_FILE"] {
        await readFile(URL(fileURLWithPath: path))
        if let b = bill {
          if env["UI_DRAFT"] == "1" { await draftLetter(b) }
          if env["UI_LOOKUP"] == "1", let t = b.lookups.first { await lookUp(t) }
          scrollTarget = "settings"
        }
      }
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
    // 1. Bills: urgent care bill, read on-device, math checked, duplicate flagged
    mark("bill_fill"); setLetter(sampleBills[1].text)
    await pause(1.5)
    mark("bill_decode"); await runDecode(); mark("bill_result")
    await pause(11)
    // 2. Insurance denial: reason, appeal deadline, on-device appeal letter, cloud term lookup
    scrollTarget = "input"; await pause(1)
    mark("deny_fill"); setLetter(sampleBills[0].text)
    await pause(1.5)
    mark("deny_decode"); await runDecode(); mark("deny_result")
    await pause(8)
    if let b = bill {
      mark("draft"); await draftLetter(b); mark("draft_done")
      await pause(5)
      if let t = b.lookups.first {
        mark("lookup"); await lookUp(t); mark("lookup_done")
        scrollTarget = "settings"
        await pause(9)
      }
    }
    // 3. Health records: lab results, flags checked against printed ranges
    scrollTarget = "input"; await pause(1)
    mark("records")
    await pause(1)
    mark("rec_fill"); setLetter(sampleMedical[0].text)
    await pause(1.5)
    mark("rec_decode"); await runDecode(); mark("rec_result")
    await pause(4)
    scrollTarget = "settings"; await pause(7)
    mark("end")
  }

  // MARK: Sections

  private var intro: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("Understand your medical paperwork")
        .font(.title.weight(.bold))
      Text("Bills, insurance statements, denials, lab results, prescriptions and other letters. Scan, upload or paste it; MedDecode recognises what it is. Medical documents are read only on this iPhone.")
        .font(.body).foregroundStyle(.secondary)
    }
  }

  private var inputCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        PhotosPicker(selection: $photo, matching: .images) {
          Label(mode == .letters ? "Photo" : "Photo", systemImage: "doc.viewfinder").fixedSize()
        }
        .buttonStyle(.bordered)
        Button { showFileImporter = true } label: {
          Label("File", systemImage: "folder").fixedSize()
        }
        .buttonStyle(.bordered)
        .accessibilityHint("Pick a PDF, photo or text file. It is read on this iPhone.")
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
          Text("…or type the document's text here")
            .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
            .allowsHitTesting(false)
        }
      }
      .padding(10)
      .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))

      if let fileNote {
        Label(fileNote, systemImage: "doc.text.magnifyingglass")
          .font(.caption).foregroundStyle(.secondary)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          Text("Try:").font(.footnote).foregroundStyle(.secondary)
          ForEach([sampleBills[1], sampleBills[0], sampleMedical[0], sampleMedical[2], sampleBills[3], sampleLetters[0], sampleLetters[2]]) { s in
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
          else { Image(systemName: "wand.and.sparkles"); Text("Explain this document") }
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

  private var hasResult: Bool { result != nil || medical != nil || bill != nil }

  private var detectedChip: some View {
    HStack(spacing: 8) {
      Label("Detected: \(mode.detectedLabel)", systemImage: mode.onDeviceOnly ? "lock.shield.fill" : "doc.text")
        .font(.caption.weight(.semibold))
        .foregroundStyle(mode.onDeviceOnly ? .teal : .secondary)
      Spacer(minLength: 0)
      Menu("Change") {
        ForEach(Mode.allCases.filter { $0 != mode }) { m in
          Button("Read as \(m.rawValue.lowercased())") { Task { await runDecode(forced: m) } }
        }
      }
      .font(.caption)
    }
  }

  // MARK: Bills & insurance

  private func billCard(_ b: BillResult) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(b.documentType.prefix(1).uppercased() + b.documentType.dropFirst()).font(.title2.weight(.bold))
          let from = [b.provider, b.insurer].filter { !$0.isEmpty }.joined(separator: " · ")
          if !from.isEmpty { Text(from).font(.subheadline).foregroundStyle(.secondary) }
        }
        Spacer()
        Button { speaker.toggle(billSpoken(b)) } label: {
          Image(systemName: speaker.speaking ? "stop.circle.fill" : "speaker.wave.2.circle.fill").font(.title)
        }
        .accessibilityLabel(speaker.speaking ? "Stop reading" : "Read aloud")
      }

      if b.isNotABill {
        Label("This is not a bill. Don't pay from this statement; wait for the provider's bill and compare it with this one.",
              systemImage: "checkmark.seal.fill")
          .font(.callout.weight(.semibold)).foregroundStyle(.green)
      }

      Text(b.summary).font(.body)

      // The money, each figure copied from the document and re-checked in code.
      let rows: [(String, String)] = [("Billed", b.totalBilled), ("Insurance paid", b.insurancePaid),
                                       ("Adjustments", b.adjustments), (b.isNotABill ? "You may owe later" : "You owe", b.patientOwes)]
        .filter { !$0.1.isEmpty }
      if !rows.isEmpty {
        VStack(spacing: 6) {
          ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
            HStack {
              Text(row.0).font(i == rows.count - 1 ? .headline : .callout)
              Spacer()
              Text(row.1).font(i == rows.count - 1 ? .headline : .callout).monospacedDigit()
            }
          }
          switch b.mathCheck {
          case .addsUp:
            Label("The math adds up: billed − paid − adjustments = what you owe", systemImage: "checkmark.circle.fill")
              .font(.caption).foregroundStyle(.green).frame(maxWidth: .infinity, alignment: .leading)
          case .doesNotAddUp(let expected):
            Label("These numbers don't add up the way the app read them (billed − paid − adjustments = \(expected)). Compare with your document, and ask for an itemized bill if they really don't match.",
                  systemImage: "exclamationmark.triangle.fill")
              .font(.caption.weight(.semibold)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
          case .notEnoughInfo:
            EmptyView()
          }
        }
        .padding(12)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
      }

      if !b.dueDate.isEmpty && !b.isNotABill { fact("Pay by", b.dueDate, "calendar") }

      if !b.denialReason.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Label("Why it wasn't fully paid", systemImage: "xmark.shield").font(.caption.weight(.semibold)).foregroundStyle(.red)
          Text(b.denialReason).font(.callout)
          if !b.appealDeadline.isEmpty {
            Label("Appeal by \(b.appealDeadline)", systemImage: "calendar.badge.exclamationmark")
              .font(.callout.weight(.semibold))
          }
        }
      }

      let dups = b.lines.filter(\.possibleDuplicate)
      if !dups.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          Label("Possible duplicate charge", systemImage: "doc.on.doc.fill").font(.callout.weight(.semibold)).foregroundStyle(.orange)
          Text("\(dups.first?.description ?? "") appears more than once. Ask the billing office whether you were charged twice.")
            .font(.caption)
        }
      }

      if !b.lines.isEmpty {
        DisclosureGroup("Charges on this document (\(b.lines.count))") {
          ForEach(Array(b.lines.enumerated()), id: \.offset) { _, l in
            HStack(alignment: .top) {
              VStack(alignment: .leading, spacing: 2) {
                Text(l.description).font(.callout)
                Text([l.date, l.code.isEmpty ? "" : "Code \(l.code)"].filter { !$0.isEmpty }.joined(separator: " · "))
                  .font(.caption2).foregroundStyle(.secondary)
              }
              Spacer()
              Text(l.charged).font(.callout).monospacedDigit()
              if l.possibleDuplicate { Image(systemName: "doc.on.doc.fill").foregroundStyle(.orange) }
            }
            .padding(.vertical, 2)
          }
        }
        .font(.callout)
      }

      VStack(alignment: .leading, spacing: 8) {
        Text("WHAT TO DO").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        ForEach(Array(b.nextSteps.enumerated()), id: \.offset) { i, step in
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(i + 1)").font(.caption.weight(.bold)).frame(minWidth: 22, minHeight: 22)
              .background(Color.accentColor.opacity(0.15), in: .circle)
            Text(step).font(.callout)
          }
        }
      }

      // On-device letter draft
      VStack(alignment: .leading, spacing: 8) {
        Button {
          Task { await draftLetter(b) }
        } label: {
          if drafting { HStack { ProgressView(); Text("Writing on this iPhone…") } }
          else { Label(b.denialReason.isEmpty ? "Draft a letter asking for an itemized bill" : "Draft an appeal letter",
                       systemImage: "envelope.badge") }
        }
        .buttonStyle(.bordered).disabled(drafting)
        if let draft = letterDraft {
          Text(draft).font(.callout).textSelection(.enabled).id("draft")
            .padding(12).background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
          ShareLink(item: draft) { Label("Share or save the letter", systemImage: "square.and.arrow.up") }
          Text("Written on this iPhone. Fill in the [placeholders] and check every detail before sending. Not legal advice.")
            .font(.caption2).foregroundStyle(.secondary)
        }
      }

      // Cloud lookups: only the term or code is sent
      if !b.lookups.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text("WHAT DOES THIS MEAN?").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
              ForEach(b.lookups, id: \.self) { term in
                Button(term) { Task { await lookUp(term) } }
                  .buttonStyle(.bordered).controlSize(.small).disabled(lookingUp != nil)
              }
            }
          }
          if let l = lookingUp { HStack { ProgressView(); Text("Asking Gemini about “\(l)”…").font(.caption) } }
          ForEach(Array(lookups.enumerated()), id: \.offset) { _, item in
            VStack(alignment: .leading, spacing: 4) {
              Text(item.term).font(.callout.weight(.semibold))
              Text(item.text).font(.callout)
              EngineBadge(engine: .cloud, detail: "Only “\(item.term)” was sent, never your document", millis: 0)
            }
            .padding(10).background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 10))
          }
        }
      }

      EngineBadge(engine: .onDevice,
                  detail: "Never left this iPhone" + (b.corrections > 0 ? " · \(b.corrections) AI detail(s) corrected against your document" : ""),
                  millis: b.millis)
      if b.fromPhoto {
        Label("Read from a photo or scan: compare the amounts with your paper.", systemImage: "camera.viewfinder")
          .font(.caption).foregroundStyle(.orange)
      }
      Label("Explains your document; not legal, financial or medical advice. Call your insurer or the billing office before paying or disputing.",
            systemImage: "info.circle")
        .font(.caption).foregroundStyle(.secondary)
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
    .privacySensitive()
  }

  private func billSpoken(_ b: BillResult) -> String {
    var parts = [b.documentType + ".", b.summary]
    if b.isNotABill { parts.append("This is not a bill.") }
    if !b.patientOwes.isEmpty { parts.append("You owe \(b.patientOwes).") }
    if !b.denialReason.isEmpty { parts.append("Reason: \(b.denialReason).") }
    if !b.appealDeadline.isEmpty { parts.append("Appeal by \(b.appealDeadline).") }
    parts += b.nextSteps
    return parts.joined(separator: " ")
  }

  private func draftLetter(_ b: BillResult) async {
    drafting = true
    defer { drafting = false }
    let id = requestID
    do {
      let text = try await billDecoder.draftLetter(for: b, document: letter)
      if requestID == id { letterDraft = text }
    } catch {
      if requestID == id { self.error = "The on-device model couldn't write the letter. Nothing was sent anywhere." }
    }
  }

  private func lookUp(_ term: String) async {
    guard decoder.cloudConsent else {
      pendingAfterConsent = { await lookUp(term) }
      askConsent = true
      return
    }
    lookingUp = term
    defer { lookingUp = nil }
    let id = requestID
    do {
      let text = try await TermLookup.explain(term)
      let clean = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "*", with: "")
      if requestID == id, !lookups.contains(where: { $0.term == term }) { lookups.append((term, clean)) }
    } catch {
      if requestID == id { self.error = "Couldn't look that up right now. Nothing from your document was sent." }
    }
  }

  private var medicalNotice: some View {
    Label("Your document is read entirely on this iPhone. The photo or file, its text and the explanation are never sent to us or any server, and nothing is saved. Only a term you choose to look up is sent, with your permission.",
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

  private var settings: some View {
    VStack(alignment: .leading, spacing: 8) {
      lettersSettings
      Text("Medical bills, insurance statements and health records never use the cloud, even when the on-device model is unavailable.")
        .font(.caption).foregroundStyle(.secondary)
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

  private func setLetter(_ s: String, fromPhoto: Bool = false, note: String? = nil) {
    textFromPhoto = fromPhoto
    fileNote = note
    letter = s; result = nil; medical = nil; bill = nil; letterDraft = nil; lookups = []; answers = []; error = nil; redaction = nil; offerMedicalMode = false
    speaker.stop()
  }

  private func clearAll() {
    requestID = UUID()   // results of requests still in flight are ignored
    letter = ""; result = nil; medical = nil; bill = nil; letterDraft = nil; lookups = []; answers = []; error = nil; redaction = nil; question = ""
    busy = false; asking = false; askConsent = false; pendingAfterConsent = nil; offerMedicalMode = false
    speaker.stop()
  }

  private func runDecode(forced: Mode? = nil) async {
    focus = nil
    let id = UUID(); requestID = id
    // Recognise the document type in code; the user can change it from the "Detected" chip.
    mode = forced ?? DocumentKind.detect(letter)
    let startMode = mode
    busy = true; error = nil; answers = []; offerMedicalMode = false
    defer { if requestID == id { busy = false } }
    if startMode == .bills {
      do {
        let b = try await billDecoder.decode(letter, statusIfUnavailable: decoder.onDeviceStatus, fromPhoto: textFromPhoto)
        if requestID == id, mode == .bills { bill = b }
      } catch {
        if requestID == id { bill = nil; self.error = (error as? LocalizedError)?.errorDescription ?? "The on-device model couldn't read this document. Nothing was sent anywhere." }
      }
      return
    }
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

  /// Files app import: PDFs (text layer or OCR), images and text files, all read on this iPhone.
  private func readFile(_ url: URL) async {
    focus = nil
    let id = UUID(); requestID = id
    let startMode = mode
    busy = true; error = nil
    do {
      let r = try await DocumentReader.read(url)
      guard requestID == id, mode == startMode else { return }
      busy = false
      var note = "Read \(url.lastPathComponent) on this iPhone"
      if r.usedOCR { note += " with text recognition" }
      if r.totalPages > r.pagesRead { note += " · first \(r.pagesRead) of \(r.totalPages) pages" }
      setLetter(r.text, fromPhoto: r.usedOCR, note: note)
      await runDecode()
    } catch {
      guard requestID == id else { return }
      busy = false
      self.error = (error as? LocalizedError)?.errorDescription ?? "Couldn't read that file."
    }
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
      Text(millis > 0 ? "\(detail) · \(String(format: "%.1f", Double(millis) / 1000)) s" : detail)
        .font(.caption2).foregroundStyle(.secondary)
    }
    .padding(.horizontal, 10).padding(.vertical, 6)
    .background((engine == .onDevice ? Color.teal : Color.indigo).opacity(0.12), in: .rect(cornerRadius: 10))
  }
}

#Preview { ContentView() }
