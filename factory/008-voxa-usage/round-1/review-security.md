VERDICT: CHANGES

### Findings

**MEDIUM 1: A client that disconnects gets streamed replies for free, so the daily chat limit can be bypassed (backend/src/main/java/com/omar/voxa/message/ChatStreamService.java:348-366, cleanUp ~270)**
- A scripted client reads the `delta` events and closes the socket before `done`. The store step is skipped because the state is no longer STREAMING, `cleanUp()` gives the unit back, and the client has already received the reply text. At 2 streams at a time this means unlimited provider calls per day. AC5 ("client disconnect counts 0") asks for this behaviour, so the spec rule needs an orchestrator decision.
- Fix: keep the unit once any `delta` has reached the client (set a flag in `onDelta` and call `reservation.keep()`). Give it back only when nothing was sent (provider error or busy before the first delta, rejection). Add a test where the client disconnects after N deltas and the counter shows 1.

**MEDIUM 2: Parallel sends with the same clientMessageId cost many AI calls but count as one (ChatService.java:121-139, store/replayAfterDuplicate ~184)**
- Non-streamed `/chat` has no per-user concurrency cap. K parallel POSTs with one new `clientMessageId` each reserve a unit and each make a provider call. Only the first write keeps its unit (`written=false` refunds the rest). Repeating this with fresh ids gives about limit*(limit+1)/2 calls a day (465 at limit 30) instead of 30.
- Fix: either keep the unit whenever the provider call succeeded (whether or not the write was a duplicate), or take a per-user in-flight slot for `/chat` and `/assist` too (reuse `InFlightLimits.acquireStream` or a dedicated cap of 2). Add a test with 10 parallel same-id sends at limit 30.

**MEDIUM 3: Non-streamed `/assist` runs the paid classification call even when both daily limits are used up (AssistService.java:58-72)**
- `assist()` classifies before any quota check. The streamed variant has the "both exhausted" pre-check, but the JSON variant does not. A user with no quota left can still trigger unlimited classifier calls (one per request, no concurrency cap), and each one ends in a 429.
- Fix: run the same pre-check as the streamed variant before `intentClassifier.classify` (both exhausted → 429 CHAT), and test that the classifier is never invoked at 0/0.

**LOW 4: Lockout key is plain SHA-256 of the email (auth/LoginThrottle.java:147)**
- Someone with a DB dump can confirm a guessed email was tried, by hashing it. The impact is small because `users.email` is stored in clear anyway.
- Fix (optional): HMAC-SHA-256 with a server-side pepper (for example derived from the JWT secret). Needs a migration that truncates the table.

### Checked, no issue
- Login: atomic reserve before BCrypt; the email is normalised in the DTO; unknown, known and locked emails give identical responses and take the same path. The lock does not reveal whether an account exists.
- IP limiter fails open when full: acceptable as documented, because the Postgres per-email lock is the primary control and failing closed would let anyone block every new address. Parsing handles IPv4-mapped, IPv4-compatible and NAT64 addresses. Clients cannot spoof the address unless a trusted proxy header is configured.
- DELETE /me: the user id comes from the principal, so there is no IDOR. Re-auth is shared with the login throttle. FK cascade plus `FOR UPDATE`. Files are deleted after commit. `forget()` plus the generation guard closes the cache race.
- /account-deletion: static and escaped, CSP `default-src 'none'`, nosniff, no lookup, fails at startup in prod without an email.
- Logs: user ids and fixed labels only; JDBC TRACE parameter logging is off; AC13 grep shows 0 hits.

## Recommendation
Fix 1–3 before merge. Item 1 contradicts AC5 as written, so the orchestrator should confirm the counting rule. LOW 4 can be a follow-up.
