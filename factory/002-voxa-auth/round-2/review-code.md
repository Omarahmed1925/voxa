VERDICT: PASS

## Code review - 002-voxa-auth, round 2

Reviewed `git diff b188ade..HEAD` (8 commits), the round-1 review, and build.md "Round 2". Tests were not rerun. CI run 47667977764 on fa59517 is green (133 backend, 122 mobile).

### Findings (no blocking issues)

- **AppTextField and AuthHeader** (`app_text_field.dart`, `auth_header.dart`). They are well scoped and reused.
  - Login and Register both use `AppTextField.email` (`login_screen.dart:96`, `register_screen.dart:98,104`). The email autofill hints depend on `forNewAccount`, so there is no duplicated config.
  - Both screens use `AuthHeader`. The `Semantics(header: true)` wrapper is a nice touch.
  - The old hand-built TextFormFields are gone, and no unused imports remain.
- **AppConfig placement.** `AppConfig.appName` (`app_config.dart:6`) is the single source. `LoginScreen.appName` and `SplashScreen.appName` are removed. A grep finds no leftover literal `'Voxa'` or old "Can't reach" strings in `mobile/lib` or `mobile/test`. The `SplashScreen.errorTitle` const interpolates the const, which is valid and keeps the tests tied to one definition.
- **Theme** (`app_theme.dart:21-31`). `inputDecorationTheme` is built in `_build`, so it covers both brightnesses. It reuses `AppSpacing.cornerRadius`. `app_theme_test.dart` checks both light and dark.
- **JwtService HS256 check** (`JwtService.java:31,66-68,76-77,83-85`).
  - It is applied on both the valid path and the `ExpiredJwtException` path, so an HS384/HS512 token cannot be treated as refreshable. The `null` header is guarded.
  - `JwtServiceTest.java:145-165` covers HS384 and HS512, valid and expired, with a 64-byte key. It also asserts that HS256 still verifies. This is a good regression test.
- **DuplicateEmailIntegrationTest** (`DuplicateEmailIntegrationTest.java`).
  - It is real: it uses Postgres and `OutputCaptureExtension`, and it forces the race path with the upper-cased email.
  - It asserts that the violation was logged (`23505` and the constraint name), so the negative assertions cannot pass vacuously.
  - It also covers a second path, the check constraint.
  - The build.md negative run shows both tests failing with `logServerErrorDetail=true`, so the test fails without the fix.
  - The fix is a single documented yml property (`application.yml:17-23`).
  - Widening `isEmailUniqueViolation` to package-private, with a comment, is an acceptable trade-off.
- **Error messages.** The network and splash texts changed (`error_interceptor.dart:9`, `splash_screen.dart:16`) and `splash_screen_test.dart` pins both. The Home greeting fix (`home_screen.dart:27-31`) and the outlined Log out button are tested. `SubmitButton` is no longer imported in Home, so there is no dead import.
- **Layering** is unchanged. `core/` has no presentation imports. `AuthHeader` imports `core/` only. No `data/` or Dio reference appears in presentation.

### Non-blocking suggestions (🟢)
- 🟢 `app_text_field.dart:8-19`: the default `AppTextField(...)` constructor is not used by any caller (only `.email` and `.name`). It is the shared base for the named constructors, so it is mildly speculative. Consider making the fields private, or removing the constructor, if no third field type is coming.
- 🟢 `AppTextField.name` sets `autocorrect = false` and `keyboardType = name`. This is reasonable, but it differs from the earlier behavior (autocorrect on). It is not covered by a test, so a reviewer may want to confirm it was intended.
- 🟢 `JwtServiceTest.java:154` uses the fully qualified `java.util.List`. Import it instead.
- 🟢 `app_theme_test.dart:23-25`: "come from one seed" only asserts the brightness. The test name overstates what it checks.
- 🟢 Carried from round 1 (still open, optional): the redundant `AsyncValue.guard` in `SplashViewModel.build`, the `_endSession` double-emit, and the broad `on Object` in `_refresh`.

### Recommendation
Ready to proceed. All round-2 items are implemented cleanly with tests. The 🟢 items are optional.
