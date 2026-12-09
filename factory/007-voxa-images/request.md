# Request: Voxa stage 7 — Image generation (feature-flagged) + /assist intent routing + Gallery

Factory: flutter-factory. Release: no. UI job: yes (Assistant image messages, Gallery).
Source: docs/voxa-spec.md "Build order" step 7, "Backend — AI provider" (image generation, IMAGE_GENERATION_ENABLED), "Backend — endpoints" (`/image`, `/assist`, `GET /images/{id}`), "Mobile — screens" 4 and 5.
Builds on stage 6 (streaming chat). The builder starts only after job 006 is merged into main; the spec may rely on the 006 spec.

Scope:
- Backend:
  - `POST /conversations/{id}/image`: Gemini image model (GEMINI_IMAGE_MODEL), inline base64 → `StorageService` (local /uploads) → `messages.image_url`. It answers 503 IMAGE_GENERATION_DISABLED when IMAGE_GENERATION_ENABLED=false (the default).
  - `GET /images/{id}`: owner only, identical 404.
  - `POST /conversations/{id}/assist`: the model classifies image vs text intent; text only when images are disabled.
  - Expose `imageGenerationEnabled` to the app. `/me/usage` belongs to stage 8, so use a response shape that stage 8 can extend.
  - Timeouts: 60 s for images, one retry on 5xx.
  - Validate image size and type.
  - No image bytes, prompts or keys in logs.
- Mobile:
  - image messages with a cached image and tap to fullscreen;
  - a Gallery grid of all generated images, with a friendly "coming soon" state when images are disabled;
  - image actions hidden or disabled when the flag is false;
  - the Assistant composer routes through `/assist`.
- `dev-fake-ai` returns a canned image so the enabled state can be screenshotted without a paid key.

Carry forward: whatever job 006's decision passes on. Release items (store compliance R1–R5) stay tracked.
Constraints: same as job 006 (backend-only key, no content or image data in logs, factory rules, squash merge).
