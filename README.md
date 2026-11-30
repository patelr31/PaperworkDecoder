<p align="center"><img src="docs/app-icon.png" width="128" alt="MedDecode app icon"></p>

# MedDecode

**Your medical bills, insurance statements and health records, explained in plain English on your iPhone. The documents never leave the phone.**

**Demo video:** https://youtu.be/DZrHqgQDqS8

Built for [#BuildHybridAI 2026](https://firebasehybridaihackathon.devpost.com/) with **Firebase AI Logic** hybrid inference on iOS. (Repository name: PaperworkDecoder.)

## The problem

Medical bills and insurance "explanation of benefits" statements are among the most confusing documents people get, and among the most expensive to misread: people pay bills they don't owe, miss appeal deadlines, and never notice duplicate charges. They're also full of the most sensitive data people have, so pasting them into a chatbot is a bad idea.

## What it does

Take a **photo**, open a **file** (PDF, including scans, images, text) or **paste** text. **MedDecode recognises what it is** (a medical bill or insurance statement, a health record, or another letter) with rules in code, no AI and nothing sent anywhere. It shows what it detected, and you can change it with one tap.

**Bills & insurance (on-device only)**
- What it is, who sent it, and what it means, in plain English
- **Billed, insurance paid, adjustments and what you owe**, each amount checked against the document, and **the math re-checked in code**
- **Possible duplicate charges** flagged (e.g. the same test billed twice)
- **"This is not a bill"** statements recognised, so nobody pays an EOB
- **Why a claim was denied**, and the **appeal deadline computed in code** from the notice date ("within 180 days of November 20, 2026" → May 19, 2027)
- An **appeal letter** (or a request for an itemized bill) **drafted on the device**, ready to share
- **"What does this mean?"** chips for jargon and CPT codes: only the term itself is looked up in the cloud (see below)

**Health records (on-device only)**
- Lab reports: every result with its **high/low flag computed in code from the reference range printed on the report** (the AI never decides a flag)
- Discharge papers and prescriptions: medicines **shown exactly as written**, STOP instructions highlighted, tapers kept whole
- Dates to remember (never the date of birth), questions to ask your doctor, read aloud

**Other letters** (tax bills, rent notices, utility shutoffs…): on-device first, with an optional, permission-based Gemini fallback that only ever sees the letter with personal details removed. A scam warning appears for letters demanding gift cards or crypto.

## How hybrid inference is used

| Step | Where | Why |
|---|---|---|
| Read photos, scans and PDFs | **On-device**: Vision OCR, PDFKit | Medical documents are private |
| Explain bills, EOBs, lab reports, discharge papers, prescriptions | **On-device only**: Apple Foundation Models (no cloud fallback, ever) | Health data never leaves the phone |
| Check amounts, math, duplicates, lab flags, medicines, deadlines | **On-device, in code** | The AI explains; code checks the facts |
| Draft an appeal letter | **On-device**: Apple Foundation Models | The letter uses your document's details |
| Explain a billing term or CPT code ("prior authorization", "CPT 99213") | **Cloud**: Gemini via **Firebase AI Logic**, with permission. **Only the term is sent** | General knowledge, no personal data |
| Explain other (non-medical) letters when the phone can't | **Cloud**: Gemini via Firebase AI Logic, redacted text only, with permission | Every user gets an answer |

On iOS 27, Firebase's `GeminiLanguageModel` conforms to Apple's `LanguageModel` protocol, so the on-device and cloud models share one `LanguageModelSession` API. Every result shows a badge saying which model answered and that the document never left the phone.

## Privacy, safety and regulations

- **No health text ever goes to the cloud**, not even redacted. Gemini's free-tier terms forbid sensitive data and allow human review; letters that look medical are blocked from the cloud automatically.
- **Nothing is saved.** Results stay in memory, are hidden in the app switcher, and are erased when the app goes to the background. Photos and files are dropped after their text is read. Logs contain only error types.
- **Every result carries a reminder** that it explains the document and isn't medical, legal or financial advice.
- We **do not claim "HIPAA compliance"**: HIPAA covers providers and plans, not an app a person chooses for their own documents. MedDecode does the stronger thing: health documents never leave the phone.

### Regulations we designed for (not legal advice)

| Rule | What it means here |
|---|---|
| HIPAA | Generally covers health providers, plans and their business associates, not an app a person chooses to read their own documents ([HHS health app guidance](https://www.hhs.gov/hipaa/for-professionals/special-topics/health-apps/)). We therefore **do not claim to be "HIPAA compliant"**; we describe what the app actually does: on-device only, nothing collected. |
| FTC Act / Health Breach Notification Rule | The FTC has penalised health apps for misleading privacy claims and unauthorised sharing (GoodRx, BetterHelp, Flo). Medical mode sends nothing anywhere and has no analytics SDKs. |
| Gemini API terms | Free-tier prompts may be reviewed by humans, and the terms say not to submit sensitive or personal information. That's why medical text never goes to Gemini, even redacted. |
| Apple App Review 1.4.1, 5.1.2, 5.1.3 | Doctor/pharmacist reminder on every medical result; explicit permission before sending anything to third-party AI; no health data in iCloud. Data processed only on the device isn't "collected" under Apple's App Privacy rules, so medical mode adds nothing to the label; Letters mode's optional Gemini use must still be declared. |
| FDA (software as a medical device) | The app restates the document and compares values only with ranges printed on it. It is instructed not to diagnose, assess risk or recommend treatment or dose changes, and doses are shown only as printed. |
| State consumer-health laws (e.g. Washington My Health My Data) | Processing happens only for the service the user asked for, with no sharing; a consumer health privacy policy would be needed before App Store release. |

## Firebase products

## Firebase products

- **Firebase AI Logic** (Gemini Developer API): term and code lookups, and the optional fallback for non-medical letters
- **Firebase App Check**: required by AI Logic. Debug provider in debug builds, App Attest in release builds

## Run it

Needs Xcode 27+ and the iOS 27 simulator, or an iPhone with Apple Intelligence (iPhone 15 Pro or newer). The simulator uses the Mac's Apple Intelligence model.

```bash
brew install xcodegen && xcodegen generate
```

1. Create a Firebase project and add an iOS app with bundle ID `dev.paperworkdecoder.app`. Put its `GoogleService-Info.plist` in `PaperworkDecoder/`.
2. In the Firebase console, open **AI Logic → Get started → Gemini Developer API**.
3. Open **App Check → Apps → Manage debug tokens**, add a token, and either run with `FIRAAppCheckDebugToken=<token>` or put it in `PaperworkDecoder/AppCheckDebugToken.txt` (git-ignored) for builds on a real iPhone.
4. Open `PaperworkDecoder.xcodeproj` and run.

Everything except term lookups and the letters fallback works without Firebase.

## Try it

- **Urgent care bill → Explain this document**: "$84.00 you owe · the math adds up · possible duplicate charge".
- **Insurance denial**: denial reason, "Appeal by May 19, 2027", **Draft an appeal letter**, then tap **Prior authorization** (cloud, term only).
- **EOB (not a bill)**: "This is not a bill".
- **Lab results**: flags from the printed ranges.
- **File**: any PDF (text or scanned), photo or text file.
- Turn on Airplane mode: bills and records still work.

## Automated checks

`tests/regress.sh <simulator-udid> <app-check-token-file>` runs every document in `tests/` through the real app (OCR, redaction, on-device and cloud paths) and saves the results to `tests/results/`. The inputs, all fictional, cover bills with duplicates, denials, "not a bill" EOBs, scanned PDFs, 20-row blood counts, many lab range formats, discharge papers with tapers and STOP lists, Spanish documents, scam letters, receipts and blank scans. They were written by separate QA and code-review agents across four rounds of testing and fixes.

## License

Apache-2.0
