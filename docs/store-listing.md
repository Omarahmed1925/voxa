# Voxa store listing answers (Google Play and App Store)

Prepared in release job 010 (2026-12-13) against `knowledge/store-google-play.md` and `knowledge/store-app-store.md`
(both verified 2026-12-05). Each data row names the code it comes from, so a later change to that code must update the
row. The owner enters these answers in Play Console and App Store Connect (`docs/release.md`); nothing here is a
credential. Privacy policy URL: `https://<backend host>/privacy`. Account deletion URL: `https://<backend host>/account-deletion`.

## Google Play: Data safety

General answers: data is encrypted in transit (HTTPS only: release manifest `usesCleartextTraffic="false"`,
`tool/check_manifest.dart`); users can request deletion (in app: Profile, Delete account; web: `/account-deletion`);
no data is used for ads or analytics; no tracking SDKs (`mobile/pubspec.yaml`).

| Play data type | Collected | Shared | Optional | Purpose | Processing | Derived from |
|---|---|---|---|---|---|---|
| Personal info: Email address | Yes | No | Required | Account management | Stored | `backend/.../user/User.java`, `auth/AuthService.register` |
| Personal info: Name (display name) | Yes | No | Required | Account management, App functionality | Stored | `user/User.java` (`display_name`) |
| Personal info: User IDs (account id) | Yes | No | Required | Account management | Stored | `users.id`, JWT subject (`security/JwtService`) |
| Messages: Other in-app messages (chat messages and replies) | Yes | Yes: Google Gemini | Required to chat | App functionality | Stored | `message/ChatService`, `ai/GeminiProvider` |
| App activity: Other user-generated content (image prompts, generated images, report notes) | Yes | Prompts: Google Gemini | Optional | App functionality | Stored | `message/ImageTurnService`, `image/`, `report/ReportService` |
| App activity: App interactions (daily usage counts) | Yes | No | Required | App functionality (daily limits) | Stored 30 days | `usage/UsageService` (`USAGE_RETENTION_DAYS`) |
| Audio: Voice or sound recordings | Yes, declared conservatively | No | Optional (mic button or Talk) | App functionality | Ephemeral | `presentation/providers/voice_view_model.dart` and `talk_view_model.dart` via `speech_to_text`: audio goes to the device's speech service (Google on most Android phones), never to Voxa |
| Location, contacts, photos, files, calendar, health, financial, web history, device IDs, crash logs, diagnostics | No | | | | | no such permission (`tool/manifest_allowlist.txt`), no SDK; server logs hold no user content (`application.yml` logging) |

Gemini sharing is declared as "shared" conservatively: Google receives message text, recent context and image prompts
to produce the reply (`ai/GeminiProvider`, consent: `consent/AiConsentInterceptor`). If the owner uses a paid Gemini
API tier that acts as a service provider only, Play's "service provider" exemption may apply; the owner decides and
keeps the privacy policy in step. Disclosure (privacy policy, `/privacy`, `/account-deletion`, consent screen): on the
free Gemini API tier, Google may use this content to improve its products and human reviewers may read it. Production
should use a paid tier (owner-only checklist).

## Apple: App Privacy (matches `mobile/ios/Runner/PrivacyInfo.xcprivacy`)

No tracking; no data used for third-party advertising. All purposes: App Functionality.

| Apple data type | Linked to user | Tracking | Derived from |
|---|---|---|---|
| Contact Info: Email Address | Yes | No | `user/User.java` |
| Contact Info: Name | Yes | No | `user/User.java` |
| Identifiers: User ID | Yes | No | `users.id` |
| User Content: Other User Content (messages, prompts, generated images, report notes) | Yes | No | `message/`, `image/`, `report/` |
| Usage Data: Product Interaction (daily counts) | Yes | No | `usage/UsageService` |
| User Content: Audio Data | No (Voxa never receives it) | No | Apple speech recognition (`NSSpeechRecognitionUsageDescription`) |

Third-party partner disclosure: Google Gemini processes message text and image prompts (App Store Connect "data
shared with partners" note and the AI consent screen, `presentation/screens/ai_consent_screen.dart`).

## Content rating

- Play (IARC questionnaire), category "All other app types": violence, sexuality, language, controlled substances,
  gambling: No. Users interact or exchange content with each other: No (no social features, every conversation is
  private to its account). Shares location: No. Digital purchases: No. Contains AI-generated content: Yes (text replies
  and images from Google Gemini, on request). Expected result: Teen / PEGI 12 (owner confirms the issued rating).
- Apple age rating (2025 questionnaire): no objectionable content by design; "AI assistant / chatbot" and generated
  content: Yes; unrestricted web access: No; user-generated content shared with others: No. Expected: 13+.
- Target audience (Play): 13 and older; not designed for children (privacy policy "Children").

## UGC and moderation stance (Play AI-generated content policy, Apple 1.2)

- AI output is visible only to the account that asked for it; there is no sharing between users.
- Every assistant reply and generated image has a Report action (flag button beside the reply, touch-and-hold or the
  viewer's flag on a gallery image; `presentation/report/`). The user picks a reason (offensive, sexual, violent,
  misleading, other) and may add a note (max 500 characters).
- The reported item is hidden for that user at once (filter), can be shown again with "Show", and is replaced in the
  AI context by a neutral notice so Gemini does not build on it (`message/ChatService.contextWindow`).
- Reports are stored in `content_reports` (V10, status `OPEN`), capped at 20 per user per hour. The owner reviews OPEN
  reports within 7 days with the query in `docs/release.md` and sets `REVIEWED`, `ACTIONED` or `DISMISSED`. A report
  whose conversation the user deleted keeps no content reference (`ON DELETE SET NULL`) and is dismissed.
  Actions: tighten the Gemini safety settings or persona (`ai/GeminiPersona`), and suspend abusive accounts.
- Gemini's own safety filters block unsafe output; blocked results show as "couldn't create" errors.

## App Review notes (paste into Play "App access" and App Store Connect "Review notes")

1. Voxa needs an account. Create one in the app (Create account: any email address, a password of 8+ characters,
   a display name); no email confirmation is needed. A ready demo account can also be given in the console fields
   only (owner creates it on the production server before submission; never commit it).
2. On the first chat Voxa shows the AI consent screen naming Google Gemini; tap "Agree and continue".
3. Voice: tap the mic, or Talk in the chat's top bar for a hands-free back-and-forth; the microphone and speech recognition prompts appear only then.
4. Report: tap the flag beside any reply or image. Delete account: Profile, Delete account.
5. Images can be off on the server (`IMAGE_GENERATION_ENABLED`); the owner states whether they are on at review time.

## Store text

- Name: Voxa. Category: Productivity (both stores).
- Short description (Play, <= 80): "A voice-first AI assistant: talk or type, hear the answer, make images."
- Subtitle (Apple, <= 30): "Talk with an AI assistant".
- Full description: "Voxa is an AI assistant you can talk to. Speak or type a question and get a clear answer, read
  aloud if you like. Ask for an image and Voxa creates it. Your conversations stay in your account, you can report any
  answer or image, and you can delete everything from Profile at any time. Voxa uses Google Gemini to write replies
  and create images, and asks for your consent first. No ads, no tracking."
