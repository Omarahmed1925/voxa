# Voxa privacy policy

Last updated: 2026-12-13. The backend serves this text at `GET /privacy` (the URL for the store listings and the
app's AI consent screen); `GET /account-deletion` is the deletion page. A backend test
(`AccountDeletionIntegrationTest.legalPagesAgreeWithThePrivacyPolicyDoc`) fetches both pages over HTTP and checks
that the shared phrases below also appear in this file, so the three cannot drift apart. The contact address on
the pages comes from `VOXA_SUPPORT_EMAIL`; nothing here hard-codes one.

Voxa is an AI assistant app: you chat by typing or speaking, can hear replies read aloud and can ask for images.
This policy says what Voxa stores, who it shares it with and how to delete it. There are no ads, no analytics and
no tracking, and no data is sold.

## What Voxa stores

- Your account: email address, display name and a password hash.
- Your conversations: messages, replies, image prompts and generated images, kept as your history until you
  delete them or your account.
- Daily usage counts: how many messages and images you sent each day, for the daily limits. Each count is
  deleted 30 days after its day (`USAGE_RETENTION_DAYS`).
- Reports you sent: the reason, an optional note and which reply or image you reported.
- Your AI consent record: the date and version of the AI notice you agreed to.
- Technical logs: an internal account id and technical events, never your messages, prompts, images, email or
  password.

## Voice

Voxa never receives or stores voice recordings. Your phone's speech recognition service (Google on Android, Apple
on iOS) turns speech into text, on the device or on its provider's servers under that provider's terms. Only the
text reaches Voxa, as a message. Replies are read aloud by the phone.

## Google Gemini

Voxa sends the text of your messages, recent messages of the same conversation and image prompts to Google
Gemini, an AI service from Google, to create replies and images. Google processes this data for Voxa under the
Gemini API terms. On the free Gemini API tier, Google may use this content to improve its products and human
reviewers may read it; on a paid tier Google does not use it to improve its products. Do not share anything private
in a chat. Your email address, password and voice recordings are never sent to Google by Voxa.

## AI consent

You agree to this on the AI consent screen before your first chat. Until you agree, chat, voice and images stay
off and the server refuses them; Profile, sign out and account deletion still work.

## Reports

You can report any AI reply or image. It is hidden for you at once and is no longer sent to Google Gemini as
context. The operator reviews open reports within 7 days. Reports you sent are deleted with your account.

## Retention

Your history stays until you delete a conversation or your account. The server keeps a fixed amount of log
(50 MB), and the oldest entries are overwritten by new ones. Database backups are kept only as long as the hosting
provider's backup period; deleted data leaves them when they expire. (Owner: state the real backup figure here
and on both pages once the host is chosen; see `docs/release.md`.)

## Delete your account

In the app: open Profile, then Delete account. Everything listed above is deleted at once. If you cannot sign in,
write to the support address shown in the app's store listing from the email address of your account; your
account and all its data are deleted within 30 days of the request. Details: `/account-deletion`.

## Security

Voxa uses HTTPS, stores only a hash of your password and keeps sign-in tokens in the phone's secure storage.

## Children

Voxa is not meant for children under 13.

## Contact

Questions about privacy: the support address shown in the app's store listing (`VOXA_SUPPORT_EMAIL`).
