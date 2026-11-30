# Devpost submission kit: Paperwork Decoder

**Deadline: Mon Nov 30, 2:00 PM PT / 5:00 PM ET.** Upload the YouTube video by about 3:30 PM ET, since processing takes time.

## Form fields

**Project name:** Paperwork Decoder

**Elevator pitch:** Snap a confusing letter. Your iPhone explains it in plain English, finds the deadline and the amount, and keeps your personal details on the phone.

**Platform:** iOS

**Built with:** firebase-ai-logic, firebase-app-check, apple-foundation-models, gemini, google-search-grounding, swiftui, vision, natural-language

**Repo:** https://github.com/patelr31/PaperworkDecoder

**Video:** (YouTube link)

### About the project (paste as-is)

## Inspiration
Tax bills, insurance denials, rent increases and benefits letters are written for lawyers, and they carry the most private data people have: names, addresses, member, claim and account numbers. Our parents, and anyone reading English as a second language, miss deadlines and pay penalties because they can't tell what a letter wants. Pasting it into a chatbot means handing all of that to a server. We wanted an assistant that explains the letter without the letter leaving the phone.

## What it does
Take a photo of a letter or paste it. Paperwork Decoder tells you what it is, who sent it, what it means in one or two plain sentences, **how much you owe**, **the deadline**, **1–3 next steps**, what happens if you ignore it, and an urgency tag (Act now / Act soon / FYI). Then ask follow-ups like "Can I appeal this?" and get a cloud answer from Gemini, which only sees the redacted letter.

## How we built it: Firebase AI Logic hybrid inference
- **On-device first.** Apple Vision reads the photo. Apple's NaturalLanguage tagger and pattern matching hide names, addresses, phone numbers, SSNs and account, member and claim numbers. Apple Foundation Models decodes the letter into a typed `@Generable` result. All of it is private, free and works in airplane mode.
- **Cloud fallback through Firebase AI Logic.** If the phone has no Apple Intelligence, the letter is longer than the on-device context, or Apple's safety filter declines it (common for medical letters), the same request goes to Gemini via Firebase AI Logic's `GeminiLanguageModel`. It uses the same Foundation Models `LanguageModelSession` API and the same schema, and it sends **only the redacted text**.
- **Cloud follow-ups.** Questions go to Gemini through Firebase AI Logic, again with the redacted letter only. Google Search grounding with sources is used when the project's quota allows it.
- **Visible hybrid.** Every answer shows which model produced it, why, how long it took, and what was hidden.
- **App Check** protects AI Logic (debug provider in development, App Attest in release).

## Challenges
Apple's on-device safety filter rejected longer prompts and many medical letters. We kept the on-device instructions short and turned the rejection into a designed fallback: redact, then ask Gemini. Keeping one structured schema that works on both models made the UI simple.

## What's next
A Share Sheet extension for scanned PDFs, adding deadlines to Reminders, multilingual output (Spanish, Hindi, Vietnamese), and a family view through Firestore where a trusted helper sees only the redacted summary.

### Testing instructions
See "Testing instructions" in the README. The on-device path works with no setup on the iOS 27 simulator (with Apple Intelligence on the Mac) or on an iPhone 15 Pro or newer. The cloud path needs a Firebase project and an App Check debug token.

## YouTube
- Title: `Paperwork Decoder: private on-device letter explainer (#BuildHybridAI, Firebase AI Logic)`
- Visibility: **Public**
- Description: the elevator pitch, plus the repo link.
