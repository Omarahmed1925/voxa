# Request — 005-voxa-voice

Release: no

Voxa stage 5 — Voice input (STT) + TTS replies (docs/voxa-spec.md build order step 5; Mobile screens §4; Tech: speech_to_text, flutter_tts).

Stacked on job 004 (branch factory/004-voxa-chat, still in its visual loop) which is stacked on job 003 (APPROVED, awaiting push + CI). This worktree (`F:/p/voxa-005`, branch factory/005-voxa-voice) starts from 004's head at creation; the orchestrator rebases it when 004 changes.

Scope (docs/voxa-spec.md is the source of truth):
- Assistant screen: a big animated mic button; live transcription shown while speaking; the final transcript is sent through the existing stage-4 chat flow (same send path as typed text; text input stays as the fallback).
- Assistant replies read aloud via TTS, with an on/off toggle in the app bar (persisted locally); stop speaking when the user starts talking, leaves the screen, or toggles off.
- Microphone (and iOS speech-recognition) permission handled gracefully on Android and iOS: pre-prompt rationale, denied, permanently denied → open settings, STT unavailable on device → text fallback with a clear message.
- STT and TTS sit behind interfaces (e.g. `SpeechInput`, `SpeechOutput`) with fakes for tests; no plugin calls in widgets.
- No backend changes expected. No AI calls from the app.

Constraints:
- Platform config: Android RECORD_AUDIO (+ queries for the speech recognizer intent if required by Android 11+ package visibility); iOS NSMicrophoneUsageDescription + NSSpeechRecognitionUsageDescription with honest, specific strings. Store-compliance review applies.
- Plugins → run `flutter pub get` and `flutter build apk --debug` once (knowledge rule); check each package per ui-system.md §10 (maintenance, compatibility with the pinned Flutter, a compile probe).
- Privacy: transcripts are user data — never logged (log-capture test with a negative control per knowledge/security.md); on-device vs cloud recognition behaviour documented for the privacy policy / Data safety notes in README "Pending before release".
- Design: use the approved design system tokens and components. Do NOT edit mobile/DESIGN_SYSTEM.md in this job: if the mic button / listening states need a new component entry, propose the exact DESIGN_SYSTEM.md addition in build.md for the owner's approval. Visual loop (visual-review.md §3A) applies; reduced motion must replace the mic animation with a static state indication.
- Emulator is shared with job 004: do all non-device work first; capture screenshots only after the orchestrator says the emulator is free.

Carry forward: anything from factory/004-voxa-chat/decision.md once it exists; until then, nothing specific.
