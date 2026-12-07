VERDICT: PASS

## Findings (stage 1 scope: scaffold splash and theme)

**Theme (pass)**
- `mobile/lib/core/theme/app_theme.dart:8-21` is the only theme file. A single seed (`0xFF5B4BDB`) feeds `ColorScheme.fromSeed` for both `Brightness.light` and `Brightness.dark`, with `useMaterial3: true`.
- `mobile/lib/app.dart:14-16` wires `theme`, `darkTheme` and `ThemeMode.system`, so both schemes are actually in use.
- The only color literal in `mobile/lib` is the seed at `app_theme.dart:8`, which is the right place for it.

**No inline colors or raw TextStyles (pass)**
- `mobile/lib/presentation/screens/splash_screen.dart` has no `Color(...)`, hex values or `TextStyle(...)`.
- Text styles come from `Theme.of(context).textTheme`: `displayMedium` (line 27), `bodyLarge` (73), `titleMedium` (94, 118) and `bodyMedium.copyWith` (124).
- Colors come from `colorScheme.primary` (90), `.error` (114) and `.onSurfaceVariant` (125). The `CircularProgressIndicator` and `FilledButton` use theme defaults.

**Dark theme by code inspection (pass, not device-verified)**
- Every color is a role-based `ColorScheme` token, so contrast follows the M3 tonal palettes in dark mode. That gives AA-level pairs for `onSurface` on `surface`, `onSurfaceVariant` on `surface`, `primary` on `surface` for the icon, and `onPrimary` on `primary` for the Retry button.
- There are no hardcoded light-only values that could break in dark mode.
- build.md (lines 246 and 298) states dark rendering was not checked on a device, and the emulator was in light mode. This is noted as an open item and is not a failure.
- Light-mode screenshots `1-connected.jpg` and `2-error-backend-stopped.jpg` render correctly. The hierarchy is Voxa title, then icon, then message, then button. The error icon is clearly red and the Retry button text is legible.

**Layout and spacing (pass)**
- There is no absolute positioning. The screen is `Scaffold` > `SafeArea` > `Center` > `SingleChildScrollView` (padding 24) > `Column(mainAxisSize.min)` (`splash_screen.dart:19-26`).
- The scroll view prevents overflow on small screens, landscape and large text scale.
- Spacing uses a local `_Spacing` constant class (`splash_screen.dart:55-61`) with values 24, 32 and 16. All are on the 8px grid and are used consistently (lines 23, 28, 72, 91, 115, 121, 129).
- Error text is center-aligned (lines 119, 127).

## Minor, non-blocking suggestions (🟡)
- 🟡 `_Spacing` is private to the splash file (`splash_screen.dart:55`). Flutter skill §14 puts shared tokens in `core`. Move it to a shared spacing token file (for example `core/theme/app_spacing.dart`) before a second screen needs it, to avoid duplication in later stages.
- 🟡 The error view repeats itself. The title "Can't reach the backend" (line 117) is followed by the body "Can't reach the server. Check that the backend is running." (screenshot 2). Consider trimming one of them.
- 🟡 The "Voxa" title moves vertically between states because the whole `Column` is vertically centered and the content below it changes height. Compare the title at y≈900 in screenshot 1 with y≈770 in screenshot 2. Pinning the title position, or reserving the status area height, would avoid the jump. It is cosmetic for a temporary screen.
- 🟡 The theme defines no component themes (such as a `FilledButton` shape) or text theme overrides. The defaults are fine for the scaffold. Add them in `app_theme.dart` when the real design arrives.
- 🟡 The status icons (lines 90, 114) have no `semanticLabel`. The adjacent text conveys the same meaning, so this is acceptable.
