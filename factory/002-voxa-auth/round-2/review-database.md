VERDICT: PASS

# Database Review - 002-voxa-auth, round 2 (final)

Scope: `git diff b188ade..HEAD` (commits `11c1659` through `fa59517`), checked against my round-1 review (`factory/002-voxa-auth/round-1/review-database.md`) and the "## Round 2" section of `factory/002-voxa-auth/build.md` (lines 517-637). I ran only read-only commands. I relied on the reported CI run 47667977764 on `fa59517` (133 backend tests) and did not rebuild.

The blocking item D1 is resolved, and the test proves the fix against real Postgres. Round 2 introduced no new database issues.

## D1 (round-1 MEDIUM, blocking): resolved

### 1. The setting is in the common section, so it applies to every profile
- `backend/src/main/resources/application.yml:17-23` sets `spring.datasource.hikari.data-source-properties.logServerErrorDetail: false`. It sits in the first YAML document, before the first `---` at `:61`, which has no `spring.config.activate.on-profile`. The `dev` (`:62-70`) and `prod` (`:73-81`) documents set only `datasource.url/username/password` and do not override `hikari`, so the property applies to dev, prod and the default profile.
- It is set as a driver property, not in the JDBC URL. The URL is env-composed in `:68` / `:79` and is replaced in tests, so a URL parameter would have been lost there. The setting is in the right place.

### 2. It also applies to Testcontainers runs
- There is no test `application.yml`. `TestSecrets.java:11` says "there is deliberately no test application.yml", and `backend/src/test/resources` does not exist. Integration tests therefore load the main `application.yml` with the default `dev` profile.
- `PostgresIntegrationTestBase.java:23-40` uses `@ServiceConnection` plus `@DynamicPropertySource` for `url`, `username` and `password` only. Neither touches `spring.datasource.hikari.*`. Spring Boot's Hikari `dataSource` bean is still bound with `@ConfigurationProperties("spring.datasource.hikari")` when `JdbcConnectionDetails` supplies the connection, so `data-source-properties` reach the pgjdbc driver in the test container too. No test class overrides the property (grep for `logServerErrorDetail` / `data-source-properties` finds only `application.yml:19,23`).
- Empirical confirmation: build.md:549-553 records a negative check. With `-Dspring.datasource.hikari.data-source-properties.logServerErrorDetail=true`, both new tests fail. With the committed config they pass. This proves the camelCase map key binds through to the driver, and that the tests detect the regression.

### 3. EMAIL_TAKEN mapping by constraint name still works
- The `AuthService` logic did not change. The only diff is `isEmailUniqueViolation`, which went from `private` to package-private (`AuthService.java:125-126`). It still walks the cause chain for a Hibernate `ConstraintViolationException` whose `getConstraintName()` equals `ux_users_email_lower` (`:128-131`), with a message-contains fallback (`:133-135`). `register` still maps that to `EmailTakenException` and rethrows anything else (`:66-74`).
- With detail logging off, pgjdbc keeps the primary message `duplicate key value violates unique constraint "ux_users_email_lower"`. That message is what Hibernate's PostgreSQL constraint-name extractor parses. `DuplicateEmailIntegrationTest.java:45-46` asserts both `isEmailUniqueViolation(thrown) == true` and `constraintName(thrown) == "ux_users_email_lower"` against real Postgres. The negative case, a CHECK violation that must not map to EMAIL_TAKEN, is asserted at `:68`.
- End to end: the compose race in build.md:560-567 (12 parallel registers, 1x 201, 11x 409, 4 `SqlExceptionHelper` lines, 0 email hits) shows the real index path ran and returned 409 without a leak.

### 4. DuplicateEmailIntegrationTest really exercises the Hibernate path on real Postgres
`backend/src/test/java/com/omar/voxa/auth/DuplicateEmailIntegrationTest.java`:
- `:28` extends `PostgresIntegrationTestBase`: full `@SpringBootTest` against `postgres:16-alpine` (`PostgresIntegrationTestBase.java:19,24`). `:27` adds `OutputCaptureExtension`.
- `:39-42` calls `userRepository.saveAndFlush` twice: first the lower-case email, then the same email in upper case. This goes through JPA/Hibernate (not `JdbcTemplate`) and skips `existsByLowerEmail`, so it reproduces the race exactly. The insert is rejected by the `lower(email)` expression index, not by an exact-match comparison.
- `:48` asserts the captured output contains `23505` and `ux_users_email_lower`. This proves `SqlExceptionHelper` actually logged the violation, so the negative assertions that follow mean something.
- `:50-54` assert the output does not contain the email in either spelling (`doesNotContainIgnoringCase` covers the upper-cased UUID as well), `Key (lower(email`, `Failing row contains`, or the BCrypt-shaped hash. `:55` asserts the exception message chain does not contain the email either. That also covers `GlobalExceptionHandler`'s `log.error("Unhandled exception", ex)` re-logging the exception, which round 1 flagged.
- `:58-74` covers the second vector I raised in round 1: a CHECK violation on `users` (`ck_users_display_name_length`) logs the constraint name but not the row, the email or the hash.
- Coverage matches the round-1 fix request (round-1 finding 1, item 2) and goes beyond it with the CHECK-violation case.

### 5. Rules
- [db] Never log PII or sensitive data (`knowledge/database.md:152`): now satisfied on the constraint-violation path. Round 1 marked this as violated.
- [security] Never log passwords, tokens, or credentials (`knowledge/security.md:66`): satisfied. Password hashes can no longer reach the log through `Failing row contains (...)`.

## Round-2 changes: no new DB issues
- The only `backend/src/main` changes are `application.yml:17-23` (above), the visibility change in `AuthService.java:125-126`, and `JwtService.java` (an HS256-only header check, with no persistence impact). There is no migration, entity, repository, query or transaction-boundary change. `V1`/`V2` are untouched, and `ddl-auto: validate` (`application.yml:11`) still passes (CI green).
- `logServerErrorDetail=false` only shortens driver exception messages. SQLState, constraint name and the primary message are unchanged, so Spring's exception translation and `noRollbackFor` behaviour in `RefreshTokenService.rotate` are unaffected.
- The new test uses the repository's parameterized derived and save paths only. It has no native SQL and no unbounded reads.
- Minor, non-blocking: the new tests commit their rows (no `@Transactional` rollback) into the shared container. The emails are UUID-unique (`:37`, `:60`), so there is no cross-test collision, and the CHECK-violation row is never persisted. No action needed.

## Non-blocking items: recorded as deferred
build.md:627-632 ("Deferred (recorded, not implemented this round) > Database") lists my round-1 observations:
- Obs 1, per-user lock race on revoke-all: build.md:628
- Obs 3, Postgres server `log_error_verbosity=terse`: build.md:629
- Obs 4, `expires_at` index together with the purge job: build.md:630. The purge job is also on README "Pending before release", `README.md:150`.
- Obs 5, pin the Postgres minor version or digest: build.md:631
- Obs 6, backup/restore strategy before deployment: build.md:632

Obs 2 (register runs as two transactions) is not in the deferred list. In round 1 I called it "acceptable as is", with an optional improvement, so its absence is not a gap. It is worth carrying into the stage-3 backlog together with obs 1, since both concern transaction boundaries in the auth path.

Obs 3 remains the one open PII-in-logs vector, now on the Postgres server side only: the container log still prints `DETAIL: Key (lower(email::text))=(...)`. It is correctly deferred to pre-deployment hardening, but it should be closed before any shared or managed DB logging is enabled.

## Applied Rules
- [db] Never log PII or sensitive data (knowledge/database.md:152): satisfied (D1 fixed and proven on real Postgres)
- [db] Never store raw passwords; never log them (knowledge/database.md:145): satisfied
- [security] Never log passwords, tokens, API keys, or credentials (knowledge/security.md:66): satisfied
- [security] Parameterized queries (knowledge/security.md:9): satisfied; no new queries
- [db] Add constraints (knowledge/database.md:23): unchanged, and both the unique and CHECK constraints are now exercised through Hibernate
- [db] Regular automated backups, test restores (knowledge/database.md:127): deferred (build.md:632)

## Recommendation
PASS. D1 is fixed in the right place. The fix applies to every profile and to Testcontainers runs, and the test against real Postgres proves both that EMAIL_TAKEN still maps and that the log no longer leaks. The negative check shows the test would catch a regression. The deferred database items are recorded in build.md:627-632. Close obs 3 (server-side `log_error_verbosity`) before deployment.
