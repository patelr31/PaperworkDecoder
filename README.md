# Paperwork Decoder

**Snap a confusing letter. Your iPhone explains it in plain English, finds the deadline and the amount, and tells you what to do, without sending your personal details anywhere.**

Built for [#BuildHybridAI 2026](https://firebasehybridaihackathon.devpost.com/) with **Firebase AI Logic** hybrid inference on iOS.

## The problem

Tax bills, insurance denials, rent notices, benefits letters: official mail is written for lawyers, and it is full of the most private data people have (names, addresses, Social Security, member and account numbers). Older adults, immigrants and anyone reading in a second language often miss deadlines or pay penalties because they couldn't tell what a letter wanted. Pasting a letter like this into a chatbot means handing that data to a server.

## What it does

1. **Photo or paste** a letter (or tap a sample: tax bill, insurance denial, rent increase).
2. The app shows **what it is, who sent it, a plain summary, how much you owe, the deadline, 1–3 next steps, what happens if you ignore it, and how urgent it is**.
3. **Ask a follow-up** ("Can I appeal this?", "Is there help paying this?") and get an answer from Gemini, grounded in Google Search with sources when the project's quota allows.

## How hybrid inference is used

| Step | Where | Why |
|---|---|---|
| Read text from the photo | **On-device**: Apple Vision OCR | Letters are private |
| Hide names, addresses, phone numbers, SSNs, account, member and claim numbers | **On-device**: regex plus Apple NaturalLanguage name tagger | Personal details never leave the phone |
| Decode the letter into a structured `@Generable Decoded` result | **On-device first**: Apple Foundation Models | Private, free, works offline |
| Same decode when the phone has no Apple Intelligence, the letter is too long for the ~4K-token on-device window, or Apple's safety filter declines it (common with medical letters) | **Cloud**: Gemini via **Firebase AI Logic** (`FirebaseAI.geminiLanguageModel`), **redacted text only** | Every user gets an answer |
| Follow-up questions | **Cloud**: Gemini via Firebase AI Logic, with **Google Search grounding** when the project's quota allows it (otherwise plain Gemini), **redacted text only** | Needs current, official rules |

Both decode paths use the same Apple Foundation Models `LanguageModelSession` API and the same schema. Firebase's `GeminiLanguageModel` conforms to Apple's `LanguageModel` protocol, so on-device and cloud are interchangeable and the UI never branches. Every result shows a badge with which model answered, why, and how long it took, plus what was hidden.

```swift
// On-device first (Decoder.swift)
let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
let result = try await session.respond(to: prompt(original), generating: Decoded.self)

// Cloud fallback via Firebase AI Logic: same API and schema, redacted text only
let gemini = FirebaseAI.firebaseAI(backend: .googleAI()).geminiLanguageModel(name: "gemini-3.5-flash-lite")
let cloud = LanguageModelSession(model: gemini, instructions: instructions)
let result = try await cloud.respond(to: prompt(redacted), generating: Decoded.self)

// Follow-ups: Gemini with Google Search grounding via Firebase AI Logic
let model = FirebaseAI.firebaseAI(backend: .googleAI())
  .generativeModel(modelName: "gemini-3.5-flash-lite", tools: [.googleSearch()])
```

A switch labelled **Simulate a phone without Apple Intelligence** forces the cloud path, so the fallback can be shown on any device.

## Firebase products

- **Firebase AI Logic** (Gemini Developer API): cloud decode fallback and grounded follow-ups
- **Firebase App Check**: required by AI Logic. Debug provider in debug builds, App Attest in release builds

## Run it

Needs Xcode 27+ and the iOS 27 simulator, or an iPhone with Apple Intelligence. The simulator uses the Mac's Apple Intelligence model, so turn it on in macOS System Settings.

```bash
brew install xcodegen && xcodegen generate
```

1. Create a Firebase project and add an iOS app with bundle ID `dev.paperworkdecoder.app`. Put its `GoogleService-Info.plist` in `PaperworkDecoder/`.
2. In the Firebase console, open **AI Logic → Get started → Gemini Developer API**.
3. Open **App Check → Apps → Manage debug tokens** and add a token. Run the app with the environment variable `FIRAAppCheckDebugToken=<that token>`, or copy the token the app prints to the Xcode console.
4. Open `PaperworkDecoder.xcodeproj` and run.

The on-device path works without Firebase. Only the cloud features need it.

## Testing instructions

- Tap **Tax bill** → **Explain this letter**. The badge says *On-device · Apple Foundation Models*. Turn off Wi-Fi and repeat: it still works.
- Tap **Insurance denial** → **Explain**. Apple's on-device safety filter often declines medical letters, so the app falls back to *Cloud · Gemini via Firebase AI Logic* using only the redacted text.
- Turn on **Simulate a phone without Apple Intelligence** to force the cloud path for any letter.
- After a result, tap **Can I appeal or dispute this?** for a cloud answer. Grounding with sources is used when the project's quota allows; on the free tier the app falls back to plain Gemini.
- **Photo of letter**: pick `demo/insurance-letter.jpg` (added to the simulator with `xcrun simctl addmedia booted demo/insurance-letter.jpg`).
- **Scripted demo**: launch with the environment variable `DEMO_MODE=1` and the app plays the whole walkthrough by itself. This is how the demo video was recorded (`demo/record.sh`, `demo/compose.py`).

All sample letters are fictional.

## Automated checks

`tests/run.sh <simulator-udid> <app-check-debug-token-file> [force-cloud 0|1] [ask 0|1]` builds the app and launches it with `TEST_DIR=tests/inputs`. The app then runs every file through the real pipeline (Vision OCR, redaction, on-device or cloud decode, optional follow-up) and logs one JSON line per input. The inputs (all fictional) cover:

| Input | What it checks |
|---|---|
| `01-receipt-photo.jpg` | A store receipt photo is recognised as already paid: no "amount due", urgency FYI, "Return by" date |
| `02-receipt-sideways-exif.jpg` | A sideways phone photo (EXIF orientation) still reads correctly |
| `03-medical-bill.txt` | SSN, date of birth, names, address, email, phone and account number are hidden before any cloud call |
| `04-long-lease-addendum.txt` | Letters over the on-device context fall back to Gemini, with names hidden |
| `05-blank-photo.jpg` | A photo with no text shows a clear message |
| `06-spanish-notice.txt` | A non-English letter is explained in English |

Issues found and fixed through these runs: receipts reported as "amount due", names and dates of birth reaching the cloud, organisation names over-hidden, a temporary Gemini "high demand" 500 error (now retried with backoff), the on-device safety-filter reason not being detected, and Vision OCR running on the main thread.

## License

Apache-2.0
