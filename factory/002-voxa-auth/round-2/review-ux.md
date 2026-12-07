VERDICT: PASS

## Scope
Read the round-1 review, the "Round 2" section of build.md, and `git diff b188ade..HEAD -- mobile README.md`. Opened `r2-02a-register-hint.jpg`, `r2-02-register-validation.jpg` and `r2-03-home.jpg`. I did not open `r2-01-login.jpg`. I did not run the app or the tests. Items 1, 4 and 6 from round 1 stay deferred as agreed.

## Requested items

**X1, password rules hint on Register: fixed**
- `register_screen.dart:115` passes `AuthValidators.newPasswordHint` to `PasswordField.helperText`. The field shows it at `password_field.dart:51`.
- `r2-02a-register-hint.jpg` shows "At least 8 characters, with a letter and a number" under Password before any input.
- `r2-02-register-validation.jpg` shows the validation error "Enter your password" in place of the hint, so the two don't stack.
- `helperMaxLines: 2` and `errorMaxLines: 3` in the theme keep the text readable at larger font sizes.

**X2, user-facing network and splash wording: fixed**
- `error_interceptor.dart:8-9` now reads "Can't connect. Check your internet connection and try again."
- The splash error title is "Couldn't connect to Voxa" (`splash_screen.dart:16`). It is also correct for 5xx and unexpected errors.
- The test at `splash_screen_test.dart:17` pins both texts and asserts that "backend" does not appear in the network message.

**X3, username autofill hint on email: fixed**
- `app_text_field.dart:358-360`: Login email uses `[email, username]`. Register email uses `[email, newUsername]`.
- Both are covered by tests.

**U5, Home placeholder: fixed**
- `home_screen.dart:24-31`: the name is trimmed, and an empty name gives "Hi!" instead of "Hi, ".
- Log out is an `OutlinedButton.icon` that is disabled while `_loggingOut`. `r2-03-home.jpg` shows "Hi, Emu" with an outlined Log out button and icon. It has the same 48dp height as before.
- Regression to note, minor: the old `SubmitButton` showed a spinner while logging out. The new button is only disabled and shows no spinner. Logout is fast and always ends logged out, so this is not a blocker.

## Refactor regression check (AppTextField, AuthHeader): no regressions found
- **Keyboard actions and focus traversal.** `AppTextField` defaults to `TextInputAction.next`. The Name, Email and Password order is unchanged. The password field is untouched, with Done and `onFieldSubmitted` calling `_submit()` (`register_screen.dart:117`).
- **Autofill.** The `AutofillGroup` in `auth_form_layout.dart` is unchanged. The Login password uses `AutofillHints.password`. Register password uses `newPassword`. Email and name hints are as above, and name uses `TextInputType.name`.
- **Inline errors.** `autovalidateMode` and the validators are passed through unchanged. `r2-02-register-validation.jpg` shows all three inline errors, with red outlines and no echo of input.
- **EMAIL_TAKEN.** `register_screen.dart:59-74` still maps it inline through `_validateEmail`. The banner is still suppressed by `!_isEmailTaken(error)` at line 90.
- **Session-ended notice.** `login_screen.dart:33-61` and `:85-87` are unchanged apart from the header swap.
- **Headers.** `AuthHeader` shows the brand with the headline as `Semantics(header: true)`. Login and Register now match: "Log in to your account" and "Create your account".

## Minor notes, not blocking
1. `AppTextField.name` sets `autocorrect: false`. That is arguably right for names, and it is a change from the old default.
2. Items 1, 4 and 6 stay deferred: inputs disabled while loading, the login banner persisting while the user edits, and `go` versus `push` for Back.

## Recommendation
Approve from the UX side. The round-2 UX items are all addressed and I found no regressions.
