# Devpost submission kit: MedDecode

**Deadline: Mon Nov 30, 2:00 PM PT / 5:00 PM ET.** Upload the YouTube video by about 3:30 PM ET, since processing takes time.

## Form fields

**Project name:** MedDecode

**Elevator pitch:** Medical bills, insurance statements and lab results, explained on your iPhone. What you owe, whether the math adds up, duplicate charges, appeal deadlines. Your documents never leave the phone.

**Platform:** iOS

**Built with:** firebase-ai-logic, firebase-app-check, apple-foundation-models, gemini, swiftui, vision, pdfkit, natural-language, avfoundation

**Repo:** https://github.com/patelr31/PaperworkDecoder

**Video:** your YouTube link for `demo/MedDecode-demo.mp4` (title and description are in the YouTube section below)

### About the project (paste as-is)

## Inspiration
Medical bills and insurance "explanation of benefits" statements are some of the most confusing, and most expensive to misread, documents people get. People pay bills they don't actually owe, miss the deadline to appeal a denial, and never notice that a test was billed twice. Those documents also carry the most sensitive data people have, so pasting them into a chatbot is a bad idea. We wanted an assistant that reads them like an expert and never sends them anywhere.

## What it does
Take a photo, open a PDF (including scans) or paste the text of a medical bill, an insurance statement, a health record or any other letter. MedDecode recognises what kind of document it is on its own, in code, and shows what it detected.

**Bills & insurance:** MedDecode explains what the document is and shows billed, insurance paid, adjustments and **what you owe**, each amount checked against the document, with **the math re-checked in code**. It flags **possible duplicate charges**, recognises **"This is not a bill"** statements, explains **why a claim was denied**, **computes the appeal deadline** from the notice date, and **drafts an appeal letter** on the device.

**Health records:** lab results with **high/low flags computed from the reference ranges printed on the report**, discharge papers and prescriptions with **medicines exactly as written** and STOP instructions highlighted, dates to remember and questions for your doctor.

Every result can be read aloud. Tap any jargon or CPT code ("prior authorization", "CPT 99213") to get a plain-English explanation.

## How we built it: Firebase AI Logic hybrid inference
- **On-device for everything personal.** Vision OCR and PDFKit read the document. Apple's on-device Foundation Models explain bills, EOBs and health records, with **no cloud fallback for health data, ever**. Works in Airplane mode.
- **Code checks the facts, not the AI.** Amounts must appear in the document, the bill's math is recomputed, duplicates are detected, lab flags come from the printed ranges, medicines must match the document word for word, and appeal deadlines are date arithmetic.
- **Cloud for general knowledge only.** Tapping a term or code sends **only that term** to Gemini through Firebase AI Logic, after the user gives permission. The badge says so: "Only 'prior authorization' was sent, never your document."
- **Hybrid for everyday letters too.** For non-medical letters (tax bills, rent notices), the on-device model answers first. If the phone can't, Gemini answers through Firebase AI Logic's `GeminiLanguageModel` (the same `LanguageModelSession` API and schema), using only the redacted letter. Letters that look medical are never sent.
- **App Check** protects AI Logic.

## Challenges
- **The on-device model makes confident mistakes with medical numbers**: normal potassium marked "high", "2 tablets once daily" paraphrased as "twice daily". We stopped trusting it for facts and verify everything against the document in code.
- **Apple's guardrails rejected many bills in structured-output mode.** Asking for plain "KEY: value" text with the permissive content-transformation guardrail, then parsing it in code, fixed it.
- **Photos and PDFs scramble tables.** We regroup OCR text into rows, straighten tilted photos, split merged PDF rows, and hide any value we can't verify instead of guessing.
- **Regulations.** We researched HIPAA, the FTC Health Breach Notification Rule, Apple's review guidelines, FDA software guidance and Gemini's terms. HIPAA doesn't cover an app a person chooses for their own documents, and "HIPAA compliant" claims are what the FTC penalised GoodRx and BetterHelp for. So we don't make that claim; we keep health documents on the phone.
- **Testing.** A test harness runs real documents through the app, and separate QA and code-review agents ran four rounds of adversarial testing. They found about 30 bugs, from a new dose shown as "STOP" to a scam letter telling people to buy gift cards, all fixed.

## What's next
Tracking bills and deadlines over time with on-device storage behind Face ID, reading multi-page statements faster, and a version for caregivers managing a parent's paperwork.

### Testing instructions
The app runs on the iOS 27 simulator (with Apple Intelligence on the Mac) or on an iPhone 15 Pro or newer. Tap the **Urgent care bill** sample → **Explain this document**, then **Insurance denial** (appeal deadline, appeal letter, "Prior authorization" lookup), then **Lab results**. The app detects each type automatically. Bills and records need no setup or network. Term lookups need a Firebase project and an App Check debug token (see README).

## YouTube

**File to upload:** `demo/MedDecode-demo.mp4` (2:17)
**Visibility:** Public

**Title** (copy):
```
MedDecode: medical bills and records explained privately on iPhone (#BuildHybridAI, Firebase AI Logic)
```

**Description** (copy):
```
MedDecode explains medical bills, insurance statements (EOBs), claim denials and health records in plain English, right on your iPhone. Your documents never leave the phone.

Scan, upload or paste a document and MedDecode recognises what it is. Then it shows:
• What you owe, with every amount checked against the document and the math re-checked in code
• Possible duplicate charges (like a test billed twice)
• "This is not a bill" statements, so you don't pay an EOB
• Why a claim was denied, and your appeal deadline, computed from the notice date
• An appeal letter, drafted on the device
• Lab results with high/low flags taken from the ranges printed on your report, not guessed by AI
• Medicines exactly as written, with STOP instructions highlighted

How it uses hybrid inference with Firebase AI Logic:
• On-device: Apple Foundation Models read and explain every medical document. No cloud fallback for health data, ever. Works in Airplane mode.
• Cloud: tap a term or code like "prior authorization" or "CPT 99213" and only that term is sent to Gemini through Firebase AI Logic, with your permission. Never your document.
• Firebase App Check protects the AI Logic endpoint.

Not medical, legal or financial advice. All documents in this demo are fictional.

Built for #BuildHybridAI 2026: https://firebasehybridaihackathon.devpost.com/
Code (Apache-2.0): https://github.com/patelr31/PaperworkDecoder

Chapters
0:00 The problem
0:11 Urgent care bill: what you owe, math check, duplicate charge
0:36 Insurance denial: reason and appeal deadline
0:56 Appeal letter drafted on the device
1:09 Cloud lookup: only the term is sent
1:22 Lab results: flags from the printed ranges
2:05 Summary

#BuildHybridAI #Firebase #FirebaseAILogic #Gemini #iOS #AppleIntelligence #HealthTech
```

## Links (copy into Devpost)

- **Repository:** https://github.com/patelr31/PaperworkDecoder
- **Video:** paste your YouTube link here after uploading
- **Hackathon:** https://firebasehybridaihackathon.devpost.com/
