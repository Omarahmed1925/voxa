VERDICT: PASS

<!-- Recorded by the orchestrator: the reviewer returned this review as text instead of writing the file. Content below is the reviewer's, unedited. -->

Reviewed: spec.md ACs 1n-1q and 2e, build.md, the 4 screenshots I opened (02, 03, 06, 07), and the login, register, splash, home, widget, and error-mapping code under mobile/lib/. I did not open screenshots 01, 04, 05, 08, 09 or the README setup section. Nothing was run; this is a read-through only.

### Findings (all acceptance criteria in scope are satisfied)

**Login and register flows**
- Inline errors are shown under each field and only after the first submit. After that they update live as the user fixes them (login_screen.dart:57-58, register_screen.dart:43, autovalidate set to onUserInteraction). Screenshot 02 shows the empty-submit errors: "Enter your name", "Enter your email", "Enter your password". They are clear and don't echo input (auth_validators.dart:10-20).
- The submit button is disabled while loading and shows a spinner with the label kept as a Semantics label (submit_button.dart:22-31). The view model also guards against double taps (login_view_model.dart:13).
- Keyboard flow works. Next moves name, then email, then password. The password field uses Done and submits (password_field.dart:42, login_screen.dart:114, register_screen.dart:125).
- Autofill is wired up. There is an AutofillGroup, `finishAutofillContext` is called on submit, and register uses `newPassword` (auth_form_layout.dart:29, register_screen.dart:124).
- The password toggle has a tooltip and is the standard 48dp IconButton (password_field.dart:47-51). The email keyboard type is set, autocorrect is off, and passwords are never trimmed.
- The login password check is "required" only, so old passwords still work (auth_validators.dart:46).

**Error messages (api_error_codes.dart:13-25, error_interceptor.dart:8-12, 31-43)**
- VALIDATION_ERROR: "Some details are not valid. Please check and try again."
- EMAIL_TAKEN: shown inline on the Email field, and the banner is suppressed for it (register_screen.dart:55-65, 91). The error clears when the user edits the email.
- INVALID_CREDENTIALS: banner "Email or password is incorrect.", never tied to a field (screenshot 07, login_screen.dart:127).
- TOKEN_EXPIRED, TOKEN_INVALID, UNAUTHORIZED: all map to "Your session has ended. Please log in again."
- Network: "Can't reach the server. Check that the backend is running."
- Timeout, unexpected, and unknown-code cases all fall back to a friendly generic message.

**Session-ended notice**
- Screenshot 06 shows an info-style banner, visually different from the red error banner.
- It is cleared after the first frame, so it shows once (login_screen.dart:38-45). It is also hidden on the first submit.
- The banner is a live region, so screen readers announce it (form_error_banner.dart:29-31).

**Splash**
- The splash shows the spinner and "Connecting…", or an error view with a cloud-off icon and a Retry button (splash_screen.dart:57-104).

**Navigation**
- The router guard keeps a logged-in user off Login and Register, and a logged-out user off Home (app_router.dart:13-28).
- Login and Register use `context.go` (login_screen.dart:120, register_screen.dart:135), which replaces the route. Logging out lands on Login via the guard.

**Home**
- Home is the spec'd placeholder: "Hi, <name>" plus Log out (screenshot 03). Log out shows a loading state and always ends logged out, even if the server can't be reached (auth_state_notifier.dart:53-59).

**Accessibility**
- Every screen scrolls and is width-capped, which suits large text and the keyboard.
- Tap targets are standard Material size.

### Minor issues (not blockers)

1. **Inputs are disabled during loading** (`enabled: !loading`, login_screen.dart:101, 112; register_screen.dart:101, 111). Disabling a focused field drops focus and hides the keyboard. After an error the user must re-tap a field. Making the fields read-only instead of disabled would keep focus.
2. **Splash error title and text are developer-oriented.** The title "Can't reach the backend" is shown for any splash error, including a 5xx on `/me` (splash_screen.dart:89). The network message says "Check that the backend is running", which means nothing to an end user (error_interceptor.dart:8-9). The same text also appears in the login and register banners when offline. Suggest "Can't connect. Check your internet connection and try again." Developer wording can wait for a later stage.
3. **Password rules are only shown after a failed submit.** Register requires 8 or more characters, a letter, and a digit, but the form shows no hint up front. A helper text such as "At least 8 characters, with a letter and a number" would avoid one failed round trip. Screenshot 02 shows no hint.
4. **The login error banner stays while the user edits** and only clears on the next submit (login_screen.dart:74-75). This is acceptable. Clearing it on input would be a small polish.
5. **The email field uses `AutofillHints.email` only.** Adding `username` on Login helps some password managers pair credentials. The same change applies to the register email field.
6. **Login and Register use `go`, so system Back from Register exits the app** instead of returning to Login. Consider `push`, or accept it as is.
7. **Home shows "Hi, " briefly** because `displayName` falls back to an empty string while `auth` is not `Authenticated` (home_screen.dart:28). This can happen during the logout transition. It is cosmetic.
8. **Later-stage notes:** a Forgot password link, an email-verification flow, and an in-app account delete (already recorded as pending in build.md) are not part of this stage. I also did not verify TalkBack behavior on a device, and the README setup section was not reviewed.

### Recommendation
Approve from the UX side. Items 1-3 are the worth-doing polish and can be folded into a later stage or an optional round.
