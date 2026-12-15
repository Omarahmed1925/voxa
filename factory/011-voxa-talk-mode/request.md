# Request: Talk mode — hands-free voice conversation

Factory: flutter-factory. Release: no. UI job: yes (new full-screen Talk view; visual loop required).
Source: owner request 2026-12-15 ("ok do it" to the Talk mode proposal). Builds on main at e1debd4 (release-2026-12-14 plus docs).
Read: docs/voxa-spec.md; mobile/DESIGN_SYSTEM.md (voice components: MicButton, VoiceStatusPanel, motion, toasts); factory/005-voxa-voice (voice research, spec, build notes); factory/006-voxa-streaming (SSE chat stream); factory/008-voxa-usage (quota); factory/010-voxa-release (AI consent gate, report).

Feature:
- A continuous voice loop entered from the Assistant screen: listen → send → stream the reply → read it aloud sentence by sentence while it streams → listen again.
- Barge-in: tapping the view (and, where the platform allows it without echo, starting to speak) stops the reply and listens again. If speak-to-interrupt is not reliable without echo cancellation, ship tap-to-interrupt and record the reason.
- Full-screen Talk view: calm Listening / Thinking / Speaking states, live transcript of what the user says, the reply text as it streams, one large Stop control (exit), and a visible way back to the chat.
- Auto-exit to the chat after a period of silence (no speech recognized); every exchange is saved in the conversation exactly like a typed/voiced message (same endpoints, clientMessageId idempotency).
- Haptic cue on each state change (light; none when the platform/system disables it); reduced motion honored; every state has icon + text and is announced.
- Fallback: when speech recognition or TTS is unavailable, or the microphone permission is denied, the Talk entry explains and offers the existing flows (permission rationale → Settings), never a dead end.
- Quota: reuse the existing daily-limit handling; when the remaining chat turns are low, show a small "N turns left" indicator in the Talk view; at the limit, stop the loop and show the existing limit message with reset time.
- Consent: the AI consent gate applies (Talk entry goes through the consent screen when not yet agreed).
- Errors (offline, provider busy, stream interrupted): stop the loop, say what happened in one line, offer Retry / back to chat.

Constraints:
- Mobile only unless the spec finds a backend gap (no new paid provider calls; no audio uploaded — speech stays with the phone's speech service; the backend still receives text only).
- No new permissions (microphone/speech already declared). Keep store disclosures accurate; if any wording changes, update docs/privacy-policy.md and docs/store-listing.md consistently.
- Same as earlier jobs: backend-only key, no content in logs (extend the log-capture tests to the Talk loop), factory rules, squash merge, DESIGN_SYSTEM.md is not edited — collect proposals in build notes for the owner.
- Real-device behaviour (echo, barge-in by voice, audible TTS) cannot be verified on the emulator: mark it UNVERIFIED and put it on the owner checklist.
- Environment preflight: Docker + emulator up before build and on every resume.
