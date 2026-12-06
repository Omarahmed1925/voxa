# Factory Backlog

Queue of features waiting for `/factory next` to process them.

## Backlog Items

Add items below using the checkbox format. The `/factory next` command processes the first unchecked item.

- [ ] improve: google play target sdk rule — `/improve google play target sdk`: confirm the current Play target API requirement from Google's official Play Console Help / developer policy page (cite URL), update knowledge/store-google-play.md (source + verified date; it still says API 34), check mobile targetSdk matches. Single sourced rule: record "eval skipped: single sourced rule, no eval tasks yet" in eval.md.
  - Also flagged by job 002 store review (factory/002-voxa-auth/round-1/review-store-compliance.md), re-verify with official sources: Play account-deletion policy incl. web deletion link (store-google-play.md:61-66); Apple 5.1.1(v) account deletion (store-app-store.md:50-55); Apple 4.8 Sign in with Apple wording (store-app-store.md:111-116); unsourced Play "standard sign-in options" rule (store-google-play.md:115-120, source or delete); "sign-in only when core" rules (store-app-store.md:118-123, store-google-play.md:122-127); min API "21" → "Flutter SDK default (24)" (store-google-play.md:18-23); add iOS deployment target ≥ Flutter minimum (15.0) + Apple minimum Xcode/SDK for uploads; Play upload-key signing; privacy manifest / privacy policy / Data safety / App Privacy rules.
- [ ] Voxa design system + component library (AppToast, skeletons, motion tokens) — design direction for approval first: propose brand, palette (light/dark + StatusColors), typography and component look in mobile/DESIGN_SYSTEM.md and get human approval of the direction before implementing; then build AppTheme tokens, AppMotion, skeleton config, AppToast, shared components per .claude/skills/flutter/ui-system.md. Do not redesign existing screens beyond adopting the components.
- [ ] Add dark mode toggle
- [ ] Implement rate limiting on API endpoints
- [ ] Add user authentication via OAuth
- [ ] Create admin dashboard
- [ ] Add export to CSV functionality

## Completed

Checked items are archived here after they move through the factory.

- [x] 001-voxa-scaffold — Voxa stage 1: scaffold + health check (APPROVE, merged 2026-12-05)
