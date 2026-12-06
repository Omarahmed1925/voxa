VERDICT: CHANGES

<!-- Recorded by the orchestrator: the reviewer returned this review as text instead of writing the file. Content below is the reviewer's, unedited. Note: the reviewer labels every finding 🟡 / non-blocking while giving the verdict CHANGES; the verdict line is recorded as given. -->

UI review of factory job 002-voxa-auth, round 1.

No blockers on accessibility or tokens. The one convention breach is a missing shared text-field widget, plus a few small consistency items.

PASSES
- Imports: all Material imports in mobile/lib use package:material_ui/material_ui.dart. No material.dart or cupertino imports.
- Tokens: no inline hex, raw TextStyle( or magic spacing in presentation/.
  - Spacing comes from mobile/lib/core/theme/app_spacing.dart:5-14, a clean 8/12/16/24/32 scale.
  - Type uses Theme.of(context).textTheme. The only copyWith calls set color from colorScheme (form_error_banner.dart:565, splash_screen.dart:460).
  - The one literal is SubmitButton._indicatorSize = 20 (submit_button.dart:644), a private constant and acceptable.
- Dark theme: correct by inspection.
  - app_theme.dart:23-35 seeds both brightnesses from one color. app.dart:14-16 sets themeMode to system.
  - FormErrorBanner uses errorContainer/onErrorContainer and secondaryContainer/onSecondaryContainer (form_error_banner.dart:539-544). Those pairs are AA-safe in both schemes, and nothing is hard-coded for light mode.
- Contrast in the evidence screenshots:
  - 07-login-invalid-credentials.png: dark red on pale pink banner, clearly legible.
  - 06-session-ended-after-reuse.png: the info banner is clearly distinct from the error banner by color and icon (info_outline vs error_outline), so color is not the only cue.
  - 02-register-validation.png: the inline errors are legible.
- Layout and keyboard: AuthFormLayout (auth_form_layout.dart:490-515) wraps Scaffold, SafeArea, Center and SingleChildScrollView, with maxWidth set to formMaxWidth 480 and mainAxisSize.min.
  - The Scaffold's default keyboard resize plus the scroll view means the form scrolls when the keyboard is open.
  - The screenshots show it centered and capped, with no overflow.
- Banner and button behavior: the banner is a liveRegion. SubmitButton disables itself while loading, which blocks double submit, and keeps its label in Semantics. The password toggle has a tooltip.
- Hierarchy: title, banner, fields, primary FilledButton, then a TextButton link. It is clear in the screenshots.

FINDINGS (all 🟡, none blocking)
1. No shared text-field widget; Email and Name fields are duplicated.
   - Where: login_screen.dart:192-201; register_screen.dart:323-331 and 333-342.
   - Why: SKILL §11 says to extract anything reused in 2+ places, and §14 says to configure fields through one shared field widget. PasswordField exists, but plain fields are hand-built each time. The Email config (keyboard type, autocorrect off, autofill hints, next action) is copied verbatim in two screens.
   - Fix: add an AppTextField or EmailField in presentation/widgets/, or add an inputDecorationTheme in AppTheme.
2. The theme has no inputDecorationTheme, so fields are the M3 default underline style (app_theme.dart:28-35; 02-register-validation.png).
   - Why: underline fields next to a cornerRadius 12 banner and pill buttons look slightly mixed. In the validation screenshot, empty fields with errors show only a red label and underline, with no container.
   - Fix: set an OutlineInputBorder using AppSpacing.cornerRadius. This ties to finding 1 and is optional but gives a more finished look.
3. Title hierarchy differs between sibling screens.
   - Where: login_screen.dart:175-179 shows "Voxa" at displayMedium with no headline. register_screen.dart:308-312 shows "Create your account" at headlineMedium with no brand.
   - Fix: pick one pattern for both, for example the brand plus a headline. At minimum, give Login a headline.
4. Duplicated constant and scaffold frame.
   - Where: 'Voxa' appears in LoginScreen.appName (login_screen.dart:113) and SplashScreen.appName (splash_screen.dart:379). The Scaffold/SafeArea/Center/SingleChildScrollView frame is repeated in home_screen.dart:67-72 and splash_screen.dart:386-391, as well as in AuthFormLayout.
   - Fix: share one app-name constant, for example in AppConfig. Optionally extract a centered-scroll scaffold; this is low priority.
5. The Home screen is a bare placeholder (home_screen.dart:75-85).
   - Why: Log out is the primary FilledButton, which is an odd emphasis for a secondary action. If the display name is empty, it renders "Hi, ". Acceptable to defer to stage 3 if tracked.
   - Fix: use an OutlinedButton or TextButton for logout.

MINOR, NO ACTION NEEDED
- AuthFormLayout has no keyboardDismissBehavior and no scroll-to-first-error. Both are nice-to-haves.

Files, all under F:\p\voxa\mobile\lib\: core\theme\app_theme.dart, core\theme\app_spacing.dart, presentation\screens\{login,register,home,splash}_screen.dart, presentation\widgets\{auth_form_layout,form_error_banner,password_field,submit_button}.dart.
