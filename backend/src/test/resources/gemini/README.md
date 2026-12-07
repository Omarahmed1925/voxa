# Gemini generateContent fixtures

Source: `factory/004-voxa-chat/research/gemini-api.md` section 6 (official docs, verified 2026-12-07).

- `request-multi-turn.json`: from the docs' multi-turn REST example (field names camelCase as in the API reference).
- CONSTRUCTED from documented field names (no example response rendered in the docs): `success.json`,
  `prompt-blocked.json`, `response-blocked-safety.json`, `error-429.json`, `error-400-bad-key.json`.
- CONSTRUCTED for edge cases (not in the research file): `multi-part.json`, `empty-candidates.json`,
  `empty-text.json`, `error-500.json`, `malformed.json`.
- `error-429-retry-delay.json`: CONSTRUCTED; `retryDelay` is NOT in the official docs (seen only in forum posts),
  so the provider reads it best-effort.
