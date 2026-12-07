VISUAL: FIX

Score: 76/100 (threshold 85, development). Blocking: required shots missing (§3A).
Images opened: v1-assistant-empty-light, v1-assistant-prompt-filled-keyboard-light, v1-assistant-long-{light,dark,text200}, v2-assistant-thinking-{light,dark,text200}, v2-assistant-failed-retry-{light,dark}, v1-assistant-failed-retry-text200, v1-home-bottom-text200. (Not re-read: v1 sending/loaded/home-loaded/home-dark/v1 failed light+dark, superseded by v2.)

| Area | Score | Evidence |
|---|---|---|
| Hierarchy & layout | 13/15 | bubbles/composer clear; 16 dp insets now symmetric in v2-thinking-light |
| Tokens/consistency | 13/15 | bubble colors, radii consistent light/dark; code token audit left to code reviewer |
| Contrast (AA) | 14/15 | v2-failed-dark: error red on dark is readable; bubbles fine light+dark |
| States completeness | 9/20 | history skeleton, paging skeleton + error row, empty dark/200%, keyboard@200%, tablet not captured |
| Text scaling | 9/10 | v1-long-text200 no clipping; failed@200 only v1 (stale) |
| Motion/polish | 8/10 | thinking dots OK; static only |
| Platform feel/identity | 10/15 | generic bubbles; empty icon is plain outlined chat glyph, little brand voice |

### Blocking
1. **Missing: history-load skeleton** (light+dark). Capture by delaying `GET /conversations/:id/messages` (dev-fake delay or throttled backend) and screenshot `/chat/:id` on open. Needs a skeleton, not a spinner; confirm in `assistant_screen.dart`.
2. **Missing: paging skeleton + "Couldn't load earlier messages - Retry" row.** Capture via a >page-size conversation, scroll to top, stall/fail the older-page request. Check the Retry touch target is >=48 dp and visible at 200%.
3. **Missing: keyboard at 200% text** (real soft IME, not hardware toolbar). Verify composer + latest bubble stay visible and the field grows with max lines.
4. **Missing: tablet width** (>=600 dp, e.g. Pixel Fold unfolded / 1280 dp). Bubbles are capped ~75% of width in the 411 dp shots; verify they cap to a readable measure (no 1000 px wide bubbles) and the composer is not stretched edge to edge.
5. **Stale evidence: failed state at 200%.** Only `v1-assistant-failed-retry-text200.jpg` exists, and it shows the old 70%-opacity bubble (washed-out blue with white text, contrast below AA). Fix 2 removed the fade, so recapture `v2-assistant-failed-retry-text200.jpg` (and v2 light/dark are good).
6. **Missing designed-state variants:** empty state in dark and 200% (only `v1-assistant-empty-light.jpg`); loaded/long exists for all three.

### Non-blocking / fixes to check
7. **Error row at 200%** (v1-failed-text200): the leading icon is vertically centered against a 3-line message, with the text hanging indent oddly; align icon to the first line (`CrossAxisAlignment.start`) in the failed-message row of the assistant message widget. Re-check in the v2 recapture.
8. **Discard/Retry at 200%**: the Retry icon shrinks relative to the label (v1-failed-text200, ~16 px vs ~48 px text); scale the icon with `MediaQuery.textScaler` or drop it. In 1.0x shots (v2-failed-light) the pair is right-aligned but inset 16 dp past the bubbles; fine.
9. **Empty state** (v1-empty-light): about 55% of the screen is blank below the chips; chips are small and centered-stacked of unequal widths. Consider equal-width chips (full width minus 32) for a stronger tap target and tidier rhythm.
10. **Disabled Send** (v1-empty-light/v2-thinking-dark): the arrow on grey has low contrast; acceptable for disabled, but the thinking-state (pending) is indistinguishable from "blank". Optional.
11. Home FAB clearance at 200% confirmed (v1-home-bottom-text200): end marker and last row clear. No action.
12. Gboard floating toolbar overlays the bubbles in v2 failed/thinking-text200 shots; hide it (disable hardware keyboard in emulator) when recapturing so bubbles are visible.

Previous iteration: none (iteration 1).
