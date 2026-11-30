# Devpost submission kit: Paperwork Decoder

**Deadline: Mon Nov 30, 2:00 PM PT / 5:00 PM ET.** Upload the YouTube video by about 3:30 PM ET, since processing takes time.

## Form fields

**Project name:** Paperwork Decoder

**Elevator pitch:** Snap a confusing letter or a medical document. Your iPhone explains it in plain English. Medical documents never leave the phone; other letters use the cloud only with your permission, after hiding the personal details it finds.

**Platform:** iOS

**Built with:** firebase-ai-logic, firebase-app-check, apple-foundation-models, gemini, swiftui, vision, natural-language, avfoundation

**Repo:** https://github.com/patelr31/PaperworkDecoder

**Video:** (YouTube link)

### About the project (paste as-is)

## Inspiration
Tax bills, insurance denials, rent increases and benefits letters are written for lawyers, and they carry the most private data people have: names, addresses, member, claim and account numbers. Our parents, and anyone reading English as a second language, miss deadlines and pay penalties because they can't tell what a letter wants. Pasting it into a chatbot means handing all of that to a server. We wanted an assistant that explains the letter on the phone, and keeps health documents there.

## What it does
Take a photo of a letter or paste it. Paperwork Decoder tells you what it is, who sent it, what it means in one or two plain sentences, **how much you owe**, **the deadline**, **1–3 next steps**, what happens if you ignore it, and an urgency tag (Act now / Act soon / FYI). Then ask follow-ups like "Can I appeal this?" and get a cloud answer from Gemini, which only sees the redacted letter.

**Medical mode (on-device only).** Lab reports, discharge papers and prescription labels are explained only by Apple's on-device model, with no cloud fallback. High/low lab flags are computed in code from the reference ranges printed on the report. Medicines are shown exactly as written. Dates are checked against the document. Every result carries a "not medical advice, check with your doctor or pharmacist" reminder. Results stay in memory, are hidden in the app switcher, and are erased when the app goes to the background.

## How we built it: Firebase AI Logic hybrid inference
- **On-device first.** Apple Vision reads the photo. Apple's NaturalLanguage tagger and pattern matching hide names, addresses, phone numbers, SSNs and account, member and claim numbers. Apple Foundation Models decodes the letter into a typed `@Generable` result. All of it is private, free and works in airplane mode.
- **Cloud fallback through Firebase AI Logic.** If the phone has no Apple Intelligence, the letter is longer than the on-device context, or Apple's safety filter declines it, and the user has allowed it, the same request goes to Gemini via Firebase AI Logic's `GeminiLanguageModel`. It uses the same Foundation Models `LanguageModelSession` API and the same schema, and it sends **only the redacted text**. Letters that look medical are never sent.
- **Cloud follow-ups.** Questions go to Gemini through Firebase AI Logic, again with the redacted letter only. Google Search grounding with sources is used when the project's quota allows it.
- **Health data stays local.** Gemini's free-tier terms say not to send sensitive or personal information, so medical documents are never sent, even redacted. A letter that looks medical is kept on the device in Letters mode too, and nothing goes to the cloud without the user's permission (Apple guideline 5.1.2).
- **Visible hybrid.** Every answer shows which model produced it, why, how long it took, and what was hidden.
- **App Check** protects AI Logic (debug provider in development, App Attest in release).

**Built-in safety checks.** Scam letters asking for gift cards, crypto or wire transfers get a red warning instead of payment steps. Receipts and "not a bill" statements are never shown as owed.

## Challenges
- **The on-device model makes confident mistakes with medical numbers.** In testing it marked normal potassium and sodium as "high", and once paraphrased "2 tablets once daily" as "twice daily". We stopped trusting it for facts: flags are computed from the printed ranges and dosing must match the document word for word.
- **Apple's safety filter rejected some prompts.** Short, neutral instructions plus the permissive content-transformation guardrail fixed most rejections.
- **Regulations.** We researched HIPAA, the FTC Health Breach Notification Rule, Apple's review guidelines, FDA software guidance and Gemini's terms. Instead of claiming "HIPAA compliance", which HIPAA doesn't grant to a consumer app, the app does the stronger thing: in Medical mode, health documents never leave the phone.
- **Self-review loops.** We built a test harness that runs real documents through OCR, redaction and both models, and used separate QA and code-review agents to find bugs. Fixes included names and a date of birth reaching the cloud, receipts shown as "owed", and Gemini "high demand" errors (now retried).

## What's next
A Share Sheet extension for scanned PDFs, adding deadlines to Reminders, multilingual output (Spanish, Hindi, Vietnamese), and a family view through Firestore where a trusted helper sees only the redacted summary.

### Testing instructions
See "Testing instructions" in the README. The on-device path works with no setup on the iOS 27 simulator (with Apple Intelligence on the Mac) or on an iPhone 15 Pro or newer. The cloud path needs a Firebase project and an App Check debug token.

## YouTube
- Title: `Paperwork Decoder: private on-device letter explainer (#BuildHybridAI, Firebase AI Logic)`
- Visibility: **Public**
- Description: the elevator pitch, plus the repo link.
