VERDICT: PASS

Opened: v1-chat-image-dark-text200, v1-viewer-gallery-light, v1-gallery-empty-text200, v1-gallery-disabled-dark. I did not open the other two review shots (chat-image-light, gallery-grid-light). I read the code for the bubble, viewer, Gallery and ApiImage.

Blocking: none.
- The flows hold: placeholder to image to viewer, Gallery tile to viewer, empty state to "Start a chat", flag off to "coming soon".
- States are covered: skeleton shaped like the content, error with Retry, failed-image tap to retry, and a stored image replayed on retry (AC28).
- Image semantics read "Generated image: <prompt>", and the placeholder is a live region (image_bubble.dart:112, 161).
- The viewer's Close button is a 48dp target at the top left.
- Reduced motion swaps the spinner for a still hourglass icon (image_bubble.dart:177-189).

Non-blocking:
1. 🟡 `api_image.dart:90` uses a bare `CircularProgressIndicator`. This is a per-image spinner, not a page spinner, so it is acceptable. Prefer the skeleton tile for consistency with the bubble. Check that it never shows on a primary path.
2. 🟡 v1-chat-image-dark-text200.jpg: at 200% text the composer hint reads "Message Voxa or d…". The "describe an image" cue is the discovery path for image generation, and it is lost. Shorten the hint to something like "Ask or describe an image", or put the cue in a helper line.
3. 🟡 v1-viewer-gallery-light.jpg: the viewer caption is small, low-contrast grey text on black. Use onSurface at 70% or higher, and confirm it reaches 4.5:1. The caption also does not scale visibly. Check that it wraps at 200% text.
4. 🟡 The viewer shows "Go to conversation" at the top right, in primary color on black. The shot is fine, but the label can wrap at 200% text. A large-text viewer shot was not provided. Add one next round or a test assertion.
5. 🟡 evidence/README.md: a client send failure at 200% text was seen once and not reproduced, and the server stored the image. Retry replays it correctly. Keep the "Not sent" copy specific for image sends, and log the case so it can be traced.
6. 🟡 v1-gallery-disabled-dark.jpg: the secondary line is small and dim, close to the contrast limit. Use bodyMedium in onSurfaceVariant at full opacity.
