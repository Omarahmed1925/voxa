VERDICT: PASS

Scope: DELETE /me, Profile → Delete account, GET /account-deletion. Verified from build.md, AccountDeletionPageController.java and the AC13 evidence. I did not re-read every test.

### Findings (none blocking)

**Satisfied**
- Discoverable in-app: Home → Profile → Delete account. The page and the dialog use the same wording.
- Real deletion, not deactivation: the user row, conversations, messages, images with their files, usage rows and refresh tokens are removed. AC13 shows 204, then 401 on the old token, then 0 rows in Postgres. Storage failures are covered by a test and logged without content.
- Re-auth is a single password prompt with a clear wrong-password error (403 `PASSWORD_INCORRECT`). It is not a barrier. The dialog field no longer autofocuses.
- Web page: public, with no login and no reinstall. It states what is deleted ("immediately and permanently") and what is kept (logs only), and gives a contact for users who cannot sign in. It is served with a CSP and nosniff.
- Support email: the prod profile refuses to start without `VOXA_SUPPORT_EMAIL` (AccountDeletionPageTest). The value is HTML-escaped.

**🟡 MEDIUM: web request path has no stated timing (AccountDeletionPageController.java:76-77)**
- Users who cannot sign in must email support. The page gives no response or completion time for that path.
- Log retention is "a short time" and is not quantified.
- Play's guidance says a web resource should state the retention period for kept data. Reviewers have accepted vague wording, but it is a rejection risk.
- Fix before the release job: add "we confirm and delete within N days" (e.g. 30) and a concrete log-rotation period. Add a short note that the email path needs a manual identity check.

**🟢 Observation: the lockout shares its counter with the deletion password check**
- A locked email (15 min) also blocks in-app deletion, and the user gets a 429. The user can retry later, and the email fallback exists.
- Acceptable. Make sure the dialog shows the 429 wait message, which the profile tests appear to cover.

**🟢 Observation: release-time declarations (already queued in the backlog)**
- The Play Console "Delete account URL" must be set to `https://<host>/account-deletion` over HTTPS.
- The Data safety form must mark "users can request data deletion". The privacy policy must match the page.
- The page says nothing about backups. Confirm that the DB backup retention matches "immediately".

### Applied Rules
- [android] In-app account deletion plus web deletion link (knowledge/store-google-play.md:61-66, listed as verified 2026-12-05)
- [ios] 5.1.1(v) in-app account deletion, not just deactivation (knowledge/store-app-store.md:50-55, listed as verified 2026-12-05)
- [all] Privacy policy and data practices must match (both files)

### Flags for Improvement Cycle
- The dates on both rules are 4 days old, so they are not stale by the 30-day test. The job 002 review and factory/backlog.md:36-38 say the rule text was never checked against the official sources. The queued re-verification should confirm the current Play wording on the web deletion link (data-retention disclosure, email-only requests) and Apple 5.1.1(v) (whether support-email-only is acceptable; Apple requires an easy in-app path, which is met).

## Recommendation
PASS. The MEDIUM item is not a blocker for this feature job, but it must be fixed before the release job tags a release.
