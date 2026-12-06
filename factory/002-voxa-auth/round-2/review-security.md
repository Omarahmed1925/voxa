VERDICT: PASS

# Security Review - 002-voxa-auth, round 2 (final)

Scope: `git diff b188ade..HEAD` (8 commits: 11c1659, 1027444, 2121e88, 98bd5ab, 01474f4, 8697fe9, 754945b, fa59517), the "## Round 2" section of build.md, and my round-1 review. This was a read-only review. I relied on CI run 47667977764 on fa59517 (passed) and on the test output in build.md. I ran no builds myself.

## Findings

No blocking issues. Both round-1 hardening items (LOW-1 and LOW-2) are fixed and tested. The round-2 mobile UI changes add no logging and do not weaken password handling.

### S1 / round-1 LOW-1: only HS256 is accepted (fixed)
- `backend/src/main/java/com/omar/voxa/security/JwtService.java:31` sets `ALGORITHM = Jwts.SIG.HS256.getId()`. Signing still uses explicit HS256 (`:57`).
- **Valid tokens.** `:66-69` parses with `parseSignedClaims`, then returns `Invalid` unless the header `alg` is HS256. The algorithm check runs before the type, subject or UUID checks, so a non-HS256 token can never become `Valid`.
- **Expired tokens.** `:75-77`: `ExpiredJwtException` maps to `Expired` only when `e.getHeader()` is HS256; anything else gives `Invalid`. This order is safe. jjwt checks the signature before it validates `exp`, so this exception only comes from a token whose signature matches our key. Only a genuine HS256 token we issued can produce `TOKEN_EXPIRED` (the refreshable state). A same-secret HS384/HS512 token gets `TOKEN_INVALID`, which is the conservative result.
- `:84-86`: `isHs256` is null-safe.
- **Tests.**
  - `JwtServiceTest.java:145-165` signs HS384 and HS512 tokens with a 64-byte secret, both valid and expired, and asserts `Invalid` for all four (`:160`, `:162`). It also asserts that a normal issued HS256 token is still `Valid`.
  - Expired HS256 still gives `Expired` (`JwtServiceTest.java:66-72`).
  - The `alg:none`, foreign-key and tamper tests from round 1 are unchanged (`:76-133`).
- The only behaviour change is that non-HS256 tokens are rejected. Nothing else in the parsing changed.

### D1 / round-1 LOW-2: no row data in DB error logs (fixed)
- `backend/src/main/resources/application.yml:17-23` sets `spring.datasource.hikari.data-source-properties.logServerErrorDetail: false`.
  - It is in the common (profile-less) document, so it applies in both dev and prod.
  - The DataSource is Boot's auto-configured Hikari pool (`DatabaseConfig.java` only adds a depends-on), so the property reaches pgjdbc.
- `DuplicateEmailIntegrationTest` runs against real Postgres 16.
  - **Unique violation** (`:36-56`). The test proves the violation was logged (`23505` plus the constraint name, `:48`), so its negative assertions are meaningful. The log does not contain:
    - the email in either case (`:51`)
    - `Key (lower(email` (`:52`)
    - `Failing row contains` (`:53`)
    - the hash (`:54`)
    
    The exception message chain does not contain the email either (`:55`).
  - **Check violation** (`:59-74`). The log contains the constraint name (`:69`) but no email, row or hash (`:71-73`).
  - **Negative control.** build.md records that both tests fail when the property is forced back to `true`.
- The `AuthService.isEmailUniqueViolation` visibility change (`AuthService.java:125-126`, private to package-private, for the test) has no security effect.
- Remaining gap (already in build.md "Deferred"): the Postgres server log itself still prints DETAIL (`log_error_verbosity`). Set it to terse before deployment.

### Round-2 mobile changes
- **Password handling is unchanged.**
  - `password_field.dart:41-42` keeps `obscureText: _obscured` (default obscured) and `enableSuggestions: false`, and `autocorrect: false` is still there.
  - The only addition is a static `helperText` (`:51`). It is the constant `AuthValidators.newPasswordHint` (`auth_validators.dart:22-23`) and never echoes user input.
  - Passwords are still sent untrimmed: `login_screen.dart:69` and `register_screen.dart:55` pass `_passwordController.text`, and `auth_request_mapper.dart:10,16` pass `password` through. Only the email and display name are trimmed.
- **AppTextField** (`mobile/lib/presentation/widgets/app_text_field.dart`) is a plain `TextFormField` wrapper used only for email and name. It has no logging, no `onChanged` side effects, and does not persist anything.
  - Autofill hints are `email` + `username` on login and `email` + `newUsername` on register (`:38-39`). These are standard identifier hints that help password managers pair the account. They are not a security concern.
  - The password field keeps `AutofillHints.password` and `newPassword`.
- **Error texts.**
  - `error_interceptor.dart:8-9`: network message.
  - `splash_screen.dart:16`: `SplashScreen.errorTitle`.
  
  Both are static strings and expose no server or exception detail. The interceptor's mapping logic is unchanged.
- **Home screen.** `home_screen.dart:27-31` shows only the display name, which is already in auth state. Logout still goes through the existing `_logout`, which clears secure storage in `finally` as before. The button is now disabled while logging out.
- `grep print(|debugPrint(|log(` over `mobile/lib` finds no matches. The Dio logger configuration is not touched.

### Secrets in round-2 commits
- I scanned `git log -p b188ade..HEAD` (excluding PNGs) for JWT-shaped strings, private keys, AWS/Google/GitHub key prefixes, and secret/password/token assignments of 8+ characters. There were no hits.
- The test-only values are:
  - `"b".repeat(64)` and `"$2a$12$" + "a".repeat(53)` in tests
  - the throwaway emulator and compose passwords named in build.md (`Emupass123`, `Race-pass-123`), which are local test-account values
- The screenshots show empty or obscured fields and the test display name only (`r2-01-login.png`, `r2-03-home.png`).
- The README additions (`README.md:152-153`) are pending-list text only, with no credentials. Keep the App Review demo account credentials in the store submission notes, never in the repo.

### Carried forward (unchanged, non-blocking)
INFO-3 (register email enumeration until stage-8 rate limiting), INFO-4 (Android auto-backup exclusion, recorded in build.md Deferred), INFO-5 and INFO-6 from round 1 still apply as written there.

## Recommendation
PASS. S1 and D1 close round-1 LOW-1 and LOW-2, each with a targeted test (and a negative control for D1). The round-2 UI work adds no credential logging, keeps the password field obscured, and sends the password untrimmed. No secrets were committed. Before deployment, set Postgres `log_error_verbosity=terse` and keep the round-1 INFO items on the pending list.
