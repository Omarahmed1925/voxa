# Retro: Job 010-voxa-release

**Date**: 2026-12-14 | **Result**: APPROVE expected (round 2 all PASS; database, performance carried over) | **Rework rounds**: 1 | **Trigger**: rework round (first Voxa release)

## Attempted
First release job. Spec was written ahead in parallel while 009 built. All 7 reviewers ran on opus over the full codebase (no release-* tag yet).

## Review summary
- Round 1: store-compliance CHANGES. Code, security, database, performance, ux, ui PASS. Round 2: all PASS (ui 92).
- Blocking (HIGH): no persistent in-app privacy-policy link. The only link was on the one-time AI consent screen. Profile and Create account had none (Play User Data, Apple 5.1.1(i)).
- MEDIUM: `API_BASE_URL` defaults to `http://10.0.2.2:8080` and the privacy URL derives from it, so a release build without dart-defines is broken. Flagged independently by store, code and security.
- MEDIUM (owner decision): the Gemini free-tier data-use disclosure was missing from the policy and consent screen.
- Fixes in round 2: in-app policy link, release URL guard, tier disclosure, hosting hardening, moderation notes. Fresh suites: backend 448/0, mobile 776.

## What went wrong
1. **Store knowledge gap.** The in-app privacy link and the AI/tier disclosure were not rules in knowledge/store-*.md. 009 listed export compliance, Gemini consent wording and UGC report/block as release-scope gaps, and they resurfaced here.
2. **Debug default shipped to release.** Three reviewers found the same cleartext emulator default. Nothing in spec or build checked release-mode config.
3. **Environment break after the API 5-hour limit.** Docker and the emulator were down on resume. The orchestrator restarted them. The same thing happened in 009, and 006 before it.
4. **Real-Gemini smoke check failed.** The owner's .env has a TODO model name. The consent gate was verified. This is an owner config item, not a code defect.
5. **Spec written in parallel with 009.** Its release assumptions (iOS 15 target, privacy surfaces) were not checked against 009's final state.

## What went right
- Three independent reviewers converged on the URL default. The store reviewer cross-checked the policy page against the app.
- Round 2 was small and every reviewer passed it. The round-2 self-check caught a 200% text wrap on Create account.

## Patterns across jobs (2+ -> improve candidates)
1. **Environment preflight on resume** (006, 009, 010). Target: .claude/skills/flutter-factory/SKILL.md and factory/SKILL.md. After any limit stop, check Docker, emulator and device before resuming the builder. The 009 preflight rule did not prevent a repeat.
2. **Store knowledge gaps** (009, 010). Target: knowledge/store-google-play.md and store-app-store.md. Add the in-app privacy link, AI/third-party data disclosure, export compliance, UGC report/block, and the target API 36 requirement.
3. **Partial or unchecked config at release** (009 plist, 010 URL default). Target: release spec template and the check_manifest/release_config tests. Release config must be asserted in every place it is set.

## Questions
- Should the release spec be generated after the preceding job merges?
- Should the owner-only items (paid tier, .env model name) be a pre-release checklist?

## Metrics
Rework rounds 1. Round-1 findings: 1 HIGH, 2 MEDIUM, 1 LOW. All fixed. Carried over: database, performance.
