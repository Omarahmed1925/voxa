VERDICT: PASS

Opened: v1-assistant-streaming-text200.jpg, v1-assistant-interrupted-light.jpg, v1-assistant-busy-light.jpg. Not opened (builder's claims taken from README and tests): the dark shots, the done shot.

Blocking: none. AC15-20 are met on the evidence.
- Streaming: the caret stays on the last word at 200% text. The mic is disabled with no page spinner.
- Interrupted: the partial text is kept. The "Reply interrupted, not saved." note has an icon plus text. Discard and Retry are visible.
- Busy: a disabled "Try again in 11 s" countdown replaces Retry. The copy is human, with no raw codes.
- Screen reader: no per-delta announcements, and one completion announcement (widget-tested: 50 deltas, 0 announcements, then 1).

Non-blocking (🟡):
1. v1-assistant-interrupted-light.jpg and v1-assistant-busy-light.jpg: the composer is enabled while an interrupted turn is unresolved. A new send can leave two failed turns on screen at once (visible in the busy shot). Either disable Send until Retry or Discard is chosen, or document that a new send implicitly discards the interrupted turn.
2. v1-assistant-interrupted-light.jpg: the Discard and Retry labels are small and the row is left-aligned. The 48 dp hit area is widget-tested, but the visual targets look smaller. Consider a visible tonal or outlined Retry so it reads as the primary action.
3. v1-assistant-busy-light.jpg: the disabled countdown is low contrast (grey on cream). Check it against 4.5:1. The text is informational, but the countdown is the only cue for when Retry becomes available.
4. v1-assistant-streaming-text200.jpg: the mic is disabled, but the "Wait for the reply to finish" hint is not visible in the shot. Confirm it is exposed as a tooltip or semantics label for screen-reader users.
5. Not shot: reduced motion, and a large-text interrupted/busy state. The README says the latter is covered by overflow tests. Fine for now, but capture both before release.
