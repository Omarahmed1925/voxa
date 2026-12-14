VERDICT: PASS

Release UX review, job 010 round 1. Screenshots opened (6): v1-consent-light.jpg, v1-consent-dark-text200.jpg,
v2-report-sheet-dark-text200.jpg, v2-hidden-reply-dark.jpg, v2-gallery-hidden-light-text200.jpg, v2-login-light-text200.jpg.
Code checked: presentation/report/{report_button,report_sheet,reported_notice}.dart, screens/gallery_screen.dart,
screens/ai_consent_screen.dart (via evidence and tests listed in build.md).

AC 5 and AC 8 are met with evidence. The consent screen names Gemini and Google, lists what is sent, links the privacy
policy, and keeps the Agree and Not now actions pinned at 200% text. The report sheet asks for a reason first, keeps Send
disabled until one is chosen, and its copy is honest ("Voxa reviews every report", with no promise of removal). Hidden
states are reversible (Show, or tap the tile to open the viewer). Report targets are 48dp IconButtons with tooltip
labels (report_button.dart:22-32).

Consent copy against behaviour: the screen says speech goes to "your phone's own speech service (Google on Android,
Apple on iOS)". That matches the documented deviation and is more accurate than "on device". No blocking mismatch.

## Blocking
None.

## Non-blocking
- 🟡 In the gallery, reporting is only reachable by long press (gallery_screen.dart:335), which users can't easily
  discover and which has no visible affordance. The viewer does have a report action. Fix: say "Touch and hold to
  report" in the tile's semantics hint, or rely on the viewer's flag and note this in DESIGN_SYSTEM proposal 3.
- 🟡 The hidden gallery tile shows only "Reported", and it is not clear that a tap reveals the image
  (v2-gallery-hidden-light-text200.jpg; gallery_screen.dart:421-447). Fix: add a secondary line "Tap to view" or a
  semantics hint "Opens the image".
- 🟡 The flag icon is iconSm and onSurfaceVariant, so it is very faint in dark mode beside the image
  (v2-hidden-reply-dark.jpg, bottom right). The 48dp target is fine. Fix: consider iconMd, or check contrast is ≥3:1
  for a non-text UI element.
- 🟡 App-bar titles do not scale at 200% text (v1-consent-dark-text200.jpg, "Before you chat"). This is a known
  app-wide pattern. Track it for a later job and do not block the release on it.
- 🟡 Consent at 200% text: the leading list icons stay small while the text doubles (v1-consent-dark-text200.jpg).
  This is acceptable, and optionally the icons could scale with the text.
- 🟡 On the consent screen, the back arrow and "Not now" overlap in purpose. Make sure both take the same declined path,
  including the info toast (v1-consent-declined-toast-light.jpg shows this only for Not now).
