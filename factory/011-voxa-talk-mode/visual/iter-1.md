VISUAL: FIX

Score: 84/100 (threshold 85, development)
Opened: 01-listening-light, 03-speaking-dark-200, 05-error-dark, 07-limit-light, 03-speaking-fold-light, v2-03-speaking-compact320-dark-200.
Not opened: all other shots (02, 04, 06, 08, 09a/b, 10/10b, 11, remaining dark/dark-200 variants, v1-*, v2 light). Code not inspected.

| Area | Score |
|---|---|
| Hierarchy & layout | 12/15 |
| Tokens & consistency | 14/15 (not verified in code) |
| Typography | 13/15 |
| Color & contrast | 14/15 |
| States (empty/error/loading) | 14/15 |
| Motion & feedback | 9/10 |
| Responsive / large text / a11y | 8/15 |
| Polish | 0/0 folded into above |

### Blocking
**1. Clipped text at 320dp @200%** - v2-03-speaking-compact320-dark-200.jpg: the "You" turn and "Voxa" label have scrolled away and the reply's first line is cut. Slivers of glyphs show just under the status hint (y~555), and the reply starts at the screen edge with no "Voxa" label. The builder accepted this as "by design", but it still reads as clipped text. Fix in the talk transcript view (mobile/lib/presentation/screens/talk/, the reverse-scroll area): wrap it in a ShaderMask or fade gradient at the top edge, and ClipRect it below the status line, so the cut looks intentional. Also keep the "Voxa" label sticky or put it above the visible text.

### Non-blocking
**🟡 Fold width (852dp)** - 03-speaking-fold-light.jpg and 01-listening-light.jpg: the transcript and status line sit left-aligned with a large empty middle, while the Stop button and the 05/07 content are centered. Constrain the transcript to a readable max width (~600dp) and center it, or align everything the same way.
**🟡 Status hint wraps at 320dp @200%** - "Tap anywhere to interrupt" takes two lines and pushes the transcript down. Acceptable, but could use a shorter hint at large text.
**🟡 Speaking-phase "You" label contrast** - 03-speaking-dark-200.jpg: the "You" and "Voxa" labels are muted. They look like AA contrast, but verify the onSurfaceVariant ratio.
