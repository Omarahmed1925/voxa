VERDICT: PASS

# Performance Review: 002-voxa-auth, Round 2 (final)

Scope: `git diff b188ade..HEAD` on `factory/002-voxa-auth`, plus a check that the round-1 notes were carried forward. Read-only review: no builds were run, and test counts come from build.md "## Round 2".

Result: none of the round-2 changes causes a performance regression. The three round-1 performance notes are all listed under build.md "## Round 2 → Deferred → Performance": the secure-storage cache, re-measuring BCrypt on the deploy host, and tracking APK size. That matches what I recommended (all three were optional).

## Findings

### Backend

**OK: the JwtService HS256 check adds no per-request allocation, and the parser is still built once**
- The `JwtParser` is still built a single time, in the constructor (`backend/src/main/java/com/omar/voxa/security/JwtService.java:44-47`). `parse` reuses it (`:66`).
- `ALGORITHM` is a `static final` String, resolved once at class load (`:31`).
- The new check `isHs256` (`:84-86`) is a null check plus `String.equals` on the header that jjwt has already parsed. It allocates nothing.
- The only change on the happy path is that `parseSignedClaims` returns a `Jws` that is kept in a local variable (`:66-70`) instead of being chained. That object was created before as well, so allocation is unchanged.
- The expired path reads `e.getHeader()` from the exception that is already thrown (`:77`), so there is no re-parse.
- The check runs after signature verification. An attacker who sends an HS384 or HS512 token makes the server compute one HMAC-SHA384/512, which costs microseconds, the same as any bad-signature token. That is not an amplification vector.
- The filter still has no DB access, so the round-1 "access-token verification never touches the DB" finding still holds.

**OK: `logServerErrorDetail: false` has no runtime cost**
- `backend/src/main/resources/application.yml:17-23` sets a pgjdbc connection property through `hikari.data-source-properties`. It is applied once, when each pooled connection is created. It changes how error messages are formatted on the client side, not the wire protocol or the query path.
- If anything it is slightly cheaper, because exception messages get shorter.
- Hikari pool size and timeouts are unchanged, so the defaults still apply (round-1 finding stands).

**OK: the `AuthService.isEmailUniqueViolation` visibility change does not affect behaviour**
- `AuthService.java:125-126` changes only from private to package-private. The cause-chain walk is unchanged and runs only on the rare race path.

### Mobile

**OK: the shared `AppTextField` and `AuthHeader` add no extra rebuilds per keystroke**
- `AppTextField` (`mobile/lib/presentation/widgets/app_text_field.dart:7-80`) is a stateless pass-through to `TextFormField`.
- It holds no listeners, `setState` or provider watches. It does not subscribe to the controller, so typing still rebuilds only the `TextFormField`/`EditableText` internals, exactly as the inline field did in round 1.
- Its named constructors are `const`-capable, and the `autofillHints` lists are `const` literals (`:37-39`, `:53`).
- `AuthHeader` (`mobile/lib/presentation/widgets/auth_header.dart:7-35`) is stateless and is used as `const AuthHeader(...)` (`login_screen.dart:83`, `register_screen.dart:87`). When the screen rebuilds on a submit-state change, Flutter therefore short-circuits the header subtree. That is an improvement over the old inline non-const `Text`.
- The screens still `setState` only in `_submit` (`login_screen.dart:58-62`, `register_screen.dart:47`). The `ref.watch` calls (`login_screen.dart:75`, `register_screen.dart:79`) still change only on submit transitions.
- `PasswordField` gained an optional `helperText` (`password_field.dart:23`, `:51`). The show/hide `setState` is still scoped to that field.

**OK: the screens still own and dispose their controllers, and no focus nodes were added**
- Login creates its controllers at `login_screen.dart:30-31` and disposes them at `:50-54`.
- Register creates them at `register_screen.dart:29-31` and disposes them at `:39-44`.
- The new widgets receive controllers as constructor parameters and never create or dispose any themselves.
- There is no `FocusNode` anywhere in `mobile/lib` (grep). Focus traversal still uses `TextInputAction.next`, so nothing new can leak.

**OK: the theme is still built once per brightness**
- `AppTheme.light` and `AppTheme.dark` are `static final` (`mobile/lib/core/theme/app_theme.dart:11-12`). The new `inputDecorationTheme` is a `const InputDecorationThemeData` (`:23-31`), so a `MaterialApp` rebuild does not reconstruct `ThemeData`.
- Outlined borders cost the same to paint as underline borders.

**OK: the Home log-out button is cheaper than before**
- `home_screen.dart:48-52` replaces `SubmitButton`, which had a loading spinner, with `OutlinedButton.icon`. It uses a `const` icon and label and disables itself while logging out.
- The greeting `trim()` (`:27-31`) runs once per `authStateProvider` change.

**OK: the other mobile changes are constants only**
- `AppConfig.appName` (`app_config.dart:6`), `SplashScreen.errorTitle` (`splash_screen.dart:16`), and the `ErrorInterceptor` message text (`error_interceptor.dart:8-9`) are compile-time constants with no runtime effect.

### Carried-forward notes (deferred, not blocking)
These are recorded in build.md "## Round 2 → Deferred → Performance" and were not re-examined beyond confirming they are untouched:
1. In-memory write-through cache in front of `SecureTokenStorage`, from stage 3 on (`auth_interceptor.dart:49`).
2. Re-measure BCrypt(12) on the deploy host. The "about 0.25 s" comments (`PasswordConfig.java:12`, `AuthService.java:29`) still disagree with the roughly 0.5 s measured locally. This is cosmetic.
3. Record an APK size baseline (`flutter build apk --analyze-size`).

The batched purge and partial index for `refresh_tokens` are listed under Database (deferred), which covers round-1 note 3.

## Applied Rules
- [backend] Use connection pooling; set connection timeouts (`knowledge/backend-performance.md` Connection Management): the Hikari data-source property is applied once per connection, and the pool is unchanged.
- [backend] Keep hot paths free of I/O and allocation (`knowledge/backend-performance.md`): the JWT verification hot path still uses one shared parser and does no DB access, and the HS256 check is O(1).
- [flutter] Jank prevention / minimize rebuilds; use `const` constructors (`knowledge/flutter-conventions.md` Performance): stateless pass-through field, `const AuthHeader`, static final themes.
- [flutter] Dispose controllers in the owning `State` (`.claude/skills/flutter/SKILL.md`): ownership stays with the screens.

## Recommendation
PASS. No round-2 change causes a performance regression, and the round-1 notes are correctly recorded as deferred. Nothing needs to change before merge.
