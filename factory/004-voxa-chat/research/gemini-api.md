# Research: Gemini generateContent REST API (job 004-voxa-chat)
All ai.google.dev/gemini-api/docs/* and ai.google.dev/api/* URLs now 301 to aistudio.google.com (still Google official). Verified 2026-12-07.
Big change: the docs now lead with a new **Interactions API** (`POST /v1beta/interactions`, snake_case, `input`/`system_instruction`). Pages for generateContent are under `?generate-content=true`, with the callout "This version of the page covers the previous **generateContent API**." No deprecation or shutdown date is stated. The default `/docs/api-errors` and `/docs/safety-settings` pages describe Interactions semantics (lowercase codes like `rate_limit_exceeded`; safety blocks become HTTP 400). Do NOT use those pages for generateContent.

## 1. Endpoint and auth  (src: aistudio.google.com/api-reference/generate-content/generate-content; /docs/api-key; /docs/text-generation?generate-content=true)
- "`POST` `https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent`". model: "The model ID, for example `gemini-2.5-flash`. Forms the resource name `models/{model}`."
- Key: the api-key page and text-generation REST examples use the header `-H "x-goog-api-key: $GEMINI_API_KEY"`. The API-reference curl uses the query param `...:generateContent?key=$GEMINI_API_KEY`, so both work. **Use the header** (inference: keeps the key out of URLs and access logs). The api-key page says: "Treat your Gemini API key like a password." / "Never check API keys into source control" / use "a backend proxy server" for client apps.
- Troubleshooting: "if a feature is in Beta release, it will only be available in the `/v1beta` API version." Use v1beta.

## 2. Request body
- `contents` (required, Content[]), `systemInstruction` (Content: "Developer set system instruction(s). Currently, text only."), `generationConfig`, `safetySettings` (SafetySetting[]: "A list of unique `SafetySetting` instances").
- Content: `role`: "Optional. The producer of the content. Must be either 'user' or 'model'."; `parts`: "Ordered `Parts`..."; Part `text`: "Inline text."
- REST example uses snake_case `"system_instruction": {"parts":[{"text":"You are a cat. Your name is Neko."}]}`. The reference field is camelCase `systemInstruction`. Pick one and test it (camelCase matches the reference).
- generationConfig: `maxOutputTokens` "The maximum number of tokens to include in a response candidate." (doc example: 1000). `temperature`/`topP`: "no longer supported and is silently ignored on Gemini 3.6 Flash and newer models". Text-gen callout: "Gemini 4 and Gemini 3.6+ models ignore custom values for" these and "will return `400` errors in a future release". **Do not send temperature.** `thinkingConfig.thinkingLevel` (e.g. "high"): "An error will be returned if this field is set for models that don't support thinking." Omit it.
- safetySettings: `{category, threshold}`. Categories: HARM_CATEGORY_HARASSMENT, _HATE_SPEECH, _SEXUALLY_EXPLICIT, _DANGEROUS_CONTENT, _JAILBREAK. Thresholds: BLOCK_LOW_AND_ABOVE, BLOCK_MEDIUM_AND_ABOVE, BLOCK_ONLY_HIGH, BLOCK_NONE, OFF. Default: "Off for Gemini 2.5 and later models" (stated on the Interactions safety page). Consider setting BLOCK_MEDIUM_AND_ABOVE for a consumer chat app.

## 3. Response  (same API-reference page)
- Top level: `candidates[]`, `promptFeedback`, `usageMetadata` ("Output only. Metadata on the generation requests' token usage.").
- Candidate: `content` (text is at `candidates[0].content.parts[*].text`; concatenate the parts), `finishReason`, `safetyRatings`, `finishMessage`, `index`.
- finishReason values: STOP, MAX_TOKENS, SAFETY ("flagged for safety reasons"), RECITATION, LANGUAGE, OTHER, BLOCKLIST, PROHIBITED_CONTENT, SPII, MALFORMED_FUNCTION_CALL, UNEXPECTED_TOOL_CALL, TOO_MANY_TOOL_CALLS, MISSING_THOUGHT_SIGNATURE, MALFORMED_RESPONSE, ESCALATION, PUP_LIMITED_DISABLED, CONTINUATION, plus IMAGE_* and NO_IMAGE. Treat unknown values as OTHER.
- promptFeedback.blockReason: "If set, the prompt was blocked and **no candidates are returned**." Values: SAFETY, OTHER, BLOCKLIST, PROHIBITED_CONTENT, IMAGE_SAFETY. So `candidates` can be missing; this is HTTP 200, not an error.
- usageMetadata: promptTokenCount, candidatesTokenCount, thoughtsTokenCount, totalTokenCount, cachedContentTokenCount, toolUsePromptTokenCount, serviceTier, ...TokensDetails.

## 4. Errors  (src: aistudio.google.com/docs/api-errors?generate-content=true; /docs/troubleshooting)
| HTTP | status | doc description / action |
|---|---|---|
| 400 | INVALID_ARGUMENT | "The request body is malformed." The example body for a bad key uses this, with reason `API_KEY_INVALID`, message "API key not valid. Please pass a valid API key." |
| 400 | FAILED_PRECOND. | "Gemini API free tier is not available in your country..." |
| 402 | RESOURCE_EXHAUSTED | Prepay credits depleted. "Don't retry this request" |
| 403 | PERMISSION_DENIED | "wrong, blocked, or leaked API key", verification or billing |
| 404 | NOT_FOUND | "The requested resource wasn't found." Includes bad model id/version (troubleshooting: "confirm ... supported model and the correct API version") |
| 429 | RESOURCE_EXHAUSTED | "exceeded one of the API's rate limits (RPM, TPM, RPD, spend, etc.)" -> "Wait and retry after a short period." |
| 500 | INTERNAL | "unexpected error"; e.g. "input context is too long" |
| 503 | UNAVAILABLE | "temporarily overloaded or down" |
| 504 | DEADLINE_EXCEEDED | "Set a larger 'timeout' in your client request" |
- Body fragments in the doc: `"code": 400`, `"status": "INVALID_ARGUMENT"`, `"message"`, `"reason": "API_KEY_INVALID"` (so the shape is `{"error":{code,message,status,details[]}}`; reason sits inside details).
- Retry (troubleshooting): retry "`429 RESOURCE_EXHAUSTED` or `503 UNAVAILABLE`" (and 408/5xx) with exponential backoff: ~1s, then 2s/4s/8s, plus jitter, with a retry cap. Do NOT retry "`400`, `402`, or `403`".
- **Retry-After / retryDelay / RetryInfo / QuotaFailure: NOT documented on any official page fetched.** Only forum posts (not authoritative) show `error.details[]` containing RetryInfo.retryDelay, sometimes missing; a daily-quota (RPD) 429 is not cured by retryDelay. If you parse details, do it optionally; never depend on it.

## 5. Models  (src: /docs/models, /docs/pricing, /api-reference/models)
- Stable text models with "Free of charge" free tier: `gemini-3.8-flash`, `gemini-3.6-flash`, `gemini-3.5-flash-lite`, `gemini-3.1-flash-lite`. Free but unlabeled: `gemini-4-hydrogen`. Preview, free: `gemini-3-flash-preview`. Not free: `gemini-3.1-pro-preview`, `gemini-4-carbon/neon/argon`.
- Deprecated (re-routed): `gemini-2.5-flash` -> 3.5-flash-lite, `gemini-2.5-pro` -> 3.8-flash. Shut down: `gemini-2.0-flash(-lite)`, `gemini-3-pro-preview`, `gemini-3.1-flash-lite-preview`. (The reference still uses the stale example `gemini-2.5-flash`. Don't copy it.)
- Docs: "Most production apps should use a specific stable model." Aliases like `gemini-flash-latest` "get hot-swapped".
- **.env.example default: `GEMINI_MODEL=gemini-3.8-flash`** (stable, free, used in the API-reference curl). Cheaper fallback: `gemini-3.5-flash-lite`. Make the model configurable.
- Free-tier RPM/RPD numbers for these text models did not render on /docs/rate-limits. **Unverified; don't hardcode quotas.**
- models.list: `GET https://generativelanguage.googleapis.com/v1beta/models`; models.get: `GET .../v1beta/models/{model}`. Model fields: name (`models/{id}`), baseModelId, version, displayName, inputTokenLimit, outputTokenLimit, supportedGenerationMethods.

## 6. Fixtures (request from the doc's multi-turn example; response CONSTRUCTED from documented field names, since no example response rendered)
Request: `{"systemInstruction":{"parts":[{"text":"You are Voxa, a helpful assistant."}]},"contents":[{"role":"user","parts":[{"text":"Hello"}]},{"role":"model","parts":[{"text":"Great to meet you. What would you like to know?"}]},{"role":"user","parts":[{"text":"I have two dogs in my house. How many paws are in my house?"}]}],"generationConfig":{"maxOutputTokens":1000}}`
OK: `{"candidates":[{"content":{"role":"model","parts":[{"text":"Two dogs have 8 paws."}]},"finishReason":"STOP","index":0}],"usageMetadata":{"promptTokenCount":42,"candidatesTokenCount":8,"totalTokenCount":50}}`
Prompt blocked (200): `{"promptFeedback":{"blockReason":"SAFETY","safetyRatings":[]},"usageMetadata":{"promptTokenCount":12,"totalTokenCount":12}}`
Response blocked (200): `{"candidates":[{"content":{"role":"model","parts":[]},"finishReason":"SAFETY","index":0}]}`. Content or parts may be absent, so null-guard.
429: `{"error":{"code":429,"message":"Resource has been exhausted (e.g. check quota).","status":"RESOURCE_EXHAUSTED"}}` (message text illustrative)
Bad key (400): `{"error":{"code":400,"message":"API key not valid. Please pass a valid API key.","status":"INVALID_ARGUMENT","details":[{"@type":"type.googleapis.com/google.rpc.ErrorInfo","reason":"API_KEY_INVALID"}]}}` (details @type is inferred; only the reason was quoted)
