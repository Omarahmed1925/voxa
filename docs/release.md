# Releasing Voxa

The steps only the owner can do (keys, consoles, hosting). Everything in the repository is ready for them (release
job 010). Never commit `key.properties`, keystores, `.env` files, the demo-account password or any real secret.

## 1. Backend in production

- Run with `SPRING_PROFILES_ACTIVE=prod`. The prod profile takes every database setting from the environment, turns
  Swagger UI and `/v3/api-docs` off (`application.yml`), never loads the `dev-fake-ai` provider, and refuses to start
  without `VOXA_SUPPORT_EMAIL`, a real `JWT_SECRET` (32+ bytes) or a database password.
- Set `GEMINI_API_KEY`, `GEMINI_CHAT_MODEL` (and the image models if `IMAGE_GENERATION_ENABLED=true`),
  `VOXA_SUPPORT_EMAIL` (the address on `/privacy` and `/account-deletion`), and the daily limits you want.
- Serve it only behind an HTTPS reverse proxy (for example Caddy or a managed load balancer with a certificate). The
  app's release build refuses plain HTTP (Android `usesCleartextTraffic="false"`, no iOS ATS exception), so the
  public URL must be `https://`.
- Keep port 8080 off the public interface: bind it to `127.0.0.1:8080` (compose: `"127.0.0.1:8080:8080"`) or leave it
  unpublished on a private network shared with the proxy, so the TLS proxy is the only way in.
- Set `AUTH_TRUSTED_PROXY_HEADER` (the client-IP header the proxy writes, e.g. `X-Real-IP`) only when the proxy is
  the only way to reach the backend. If clients can reach 8080 directly they can forge that header and dodge the
  login throttle; leave it empty then.
- Gemini tier: use a paid (billing-enabled) Gemini API project in production. On the free tier Google may use
  prompts and replies to improve its products and human reviewers may read them; the privacy policy, both pages
  and the consent screen say so, and `docs/store-listing.md` ties the Data safety "shared" answer to this choice.
- `docker-compose.yml` is the development stack. For production on one host: keep the Postgres port unpublished
  (remove `ports:` from `postgres` or bind it to `127.0.0.1`), set `SPRING_PROFILES_ACTIVE=prod` and the secrets in
  the host's `.env`, keep the `uploads` volume on backed-up storage, and put the HTTPS proxy in front of port 8080.
  With a managed Postgres, set `log_error_verbosity = terse` (as the compose file does).
- Backups: note the provider's backup retention period, then write the real figure into `docs/privacy-policy.md`
  and both pages (`legal/PrivacyPolicyPageController`, `legal/AccountDeletionPageController`); the consistency test
  in `AccountDeletionIntegrationTest` keeps them aligned.
- Check: `https://<host>/privacy` and `https://<host>/account-deletion` load and show your support address;
  `https://<host>/swagger-ui.html` answers 404.

## 2. Android (Google Play)

1. Upload key, once (keep it and its passwords outside the repository, in a password manager):
   `keytool -genkey -v -keystore ~/voxa-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Create `mobile/android/key.properties` (git-ignored; `git check-ignore mobile/android/key.properties` prints it):
   ```
   storeFile=/absolute/path/to/voxa-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```
   Without this file a release build is signed with the debug key and Gradle prints a warning; a bundle built in CI
   (`CI` set) fails instead.
3. Check the URLs, then build (both URLs must be `https://`):
   `cd mobile && dart run tool/check_manifest.dart --api-base-url=https://<host> --privacy-policy-url=https://<host>/privacy`
   (after a `flutter build apk --release`; it also checks permissions, HTTPS only and backup off, as CI does), then
   `flutter build appbundle --release --dart-define=API_BASE_URL=https://<host> --dart-define=PRIVACY_POLICY_URL=https://<host>/privacy`.
   A release build without these defines would point at the emulator URL `http://10.0.2.2:8080`: it starts on a
   "This build is misconfigured" screen instead of the app (`lib/core/config/release_config.dart`, `main.dart`).
4. Play Console: enrol in Play App Signing and upload the bundle; Data safety, content rating, target audience and
   the AI-generated content declaration from `docs/store-listing.md`; privacy policy URL `https://<host>/privacy`;
   delete-account URL `https://<host>/account-deletion`; App access with the review notes.
5. targetSdk is 36 (Play requires API 36 for new apps and updates from 2026-08-31,
   https://support.google.com/googleplay/android-developer/answer/11926913). R8 shrinking stays on for release; the
   release build was smoke-tested on the emulator in job 010.

## 3. iOS (App Store), needs a Mac with Xcode

1. `cd mobile && flutter pub get && cd ios && pod install` (flutter_tts is CocoaPods-only; its podspec asks iOS 8.0
   and Swift 4.2, below the app's 15.0 target, so no override is needed).
2. Open `ios/Runner.xcworkspace`, set the team and bundle id, then
   `flutter build ipa --dart-define=API_BASE_URL=https://<host> --dart-define=PRIVACY_POLICY_URL=https://<host>/privacy`.
3. Xcode Organizer: generate the privacy report and compare it with `ios/Runner/PrivacyInfo.xcprivacy` and the App
   Privacy answers in `docs/store-listing.md` (confirm whether the Flutter engine reports SystemBootTime or
   DiskSpace). Export compliance is answered in `Info.plist` (`ITSAppUsesNonExemptEncryption = NO`: HTTPS only).
4. Test on a real iPhone: microphone and speech prompts, speech-to-text, spoken replies.
5. App Store Connect: App Privacy, age rating, review notes and the demo account (console fields only).

## 4. Demo account for reviewers

Create it on the production server just before submission (in the app: Create account), agree to the AI notice once
so reviewers see a ready chat, and enter the email and password only in the console fields. Delete it after review
(Profile, Delete account) or change its password.

## 5. Reviewing reports (within 7 days, as the privacy policy says)

```sql
SELECT r.id, r.created_at, r.kind, r.reason, r.note, m.content AS reported_reply, i.id AS image_id
FROM content_reports r
LEFT JOIN messages m ON m.id = r.message_id
LEFT JOIN images i ON i.id = r.image_id
WHERE r.status = 'OPEN'
ORDER BY r.created_at;

UPDATE content_reports SET status = 'REVIEWED' WHERE id = '<report id>';  -- or ACTIONED / DISMISSED
```

A report whose conversation was deleted has `message_id` and `image_id` NULL (`ON DELETE SET NULL`): there is
nothing left to review, so set it to `DISMISSED` (`UPDATE content_reports SET status = 'DISMISSED' WHERE status = 'OPEN'
AND message_id IS NULL AND image_id IS NULL;`).

Run it on the database directly (no admin UI yet). Act on patterns (Gemini safety settings, persona, abusive
accounts); never copy report notes or content into tickets or logs.

## 6. Physical-device checks before each release

Android and iOS: sign up, consent, voice input (on-device or network recognizer), spoken replies, an image, a
report, account deletion. The emulator cannot check real speech recognition.
