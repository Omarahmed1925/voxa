# App Store Review Guidelines Checklist

**Scope**: [ios] [compliance] [flutter]

**Last Verified**: 2026-12-05

---

## Functionality

- **Apps must function as described**: The app does what it claims. Screenshots and description must match functionality.
  - **Why**: Apple reviews apps before release; must meet promises.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (Functionality), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No spam, manipulation, or false claims**: Don't mislead users about app purpose, features, or behavior.
  - **Why**: Protects users; prevents scams.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Privacy & Data

- **Privacy policy required**: Link prominently in app and on App Store listing. Must disclose data practices.
  - **Why**: Users must know what data is collected.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (Privacy), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **App Privacy details form**: Disclose data collected, shared, purposes, retention periods, and security.
  - **Why**: Transparency; App Store uses this to rank apps by privacy.
  - **Source**: https://developer.apple.com/app-store/app-privacy/ (App Privacy), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Privacy Manifest (iOS 17+)**: Declare all APIs used (PrivacyInfo.xcprivacy). Include NSPrivacyTracking and NSPrivacyTrackingDomains if applicable.
  - **Why**: Apple requires transparency on data tracking; prevents hidden tracking.
  - **Source**: https://developer.apple.com/documentation/bundleresources/privacy_manifest_files (Privacy Manifest), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **In-app account deletion**: If users can create accounts, they must be able to delete them in-app (not by contacting support).
  - **Why**: GDPR/CCPA compliance; user control.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (Accounts), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Permissions

- **Request permissions only when needed**: Each permission must have clear user-facing context.
  - **Why**: Users distrust apps that overreach.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Camera, location, contacts, photos, calendar, microphone**: Explain why each is used. Show permission prompt at first use, not on launch.
  - **Why**: Users must understand data usage; reduces surprise denials.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Health, fitness, home data**: Extra scrutiny. Must have clear privacy practices.
  - **Why**: Sensitive data; Apple is strict.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## In-App Purchases & Subscriptions

- **In-App Purchase Required**: All paid features must use App Store In-App Purchase (not external payment).
  - **Why**: Apple policy; users expect billing through App Store.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (In-App Purchase), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Subscription cancellation**: Users must be able to cancel subscriptions in Settings > Subscriptions (iOS handles this automatically if set up correctly).
  - **Why**: User control; easier customer service.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Clear pricing and free trial terms**: If offering free trials, clearly show length, what's included, price after trial, and cancellation terms before user commits.
  - **Why**: Prevents disputes; transparency.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Sign-In & Authentication

- **Sign-in options (Sign in with Apple required if other sign-ins offered)**: If you offer Google, Facebook, or other third-party sign-in, you must also offer Sign in with Apple at the same prominently.
  - **Why**: Apple policy ensures user choice.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (Sign in with Apple), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Don't require sign-in unless core**: Users should be able to try basic functionality before sign-in.
  - **Why**: Reduces friction; users distrust forced sign-ups.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Content & User-Generated Content

- **Age rating (IARC)**: All apps must have an age rating (4+, 12+, 17+).
  - **Why**: Protects children; transparency.
  - **Source**: https://developer.apple.com/app-store/review/guidelines/ (Age Ratings), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **User-generated content**: If users can post content, app must have moderation or user-reporting. No illegal content, hate speech, or explicit material tolerated.
  - **Why**: Legal liability; prevents abuse.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## App Metadata & Store Listing

- **App name, description, screenshots**: Must accurately represent functionality. No fake screenshots or misleading claims.
  - **Why**: Users see these first; must match app.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Screenshots (at least one required)**: Show real app UI. Use correct aspect ratios and formats per Apple guidelines.
  - **Why**: Users must see what they're downloading.
  - **Source**: https://developer.apple.com/app-store/app-preview/ (App Preview & Screenshots), verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Keywords**: Choose relevant terms. No keyword stuffing or unrelated keywords.
  - **Why**: Helps discoverability; prevents manipulation.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Prohibited Content

- **No malware, spyware, phishing**: App must not attempt unauthorized access, credential theft, or hidden data collection.
  - **Why**: Security; Apple scans all apps.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No monetizing accessibility features**: Accessibility APIs must not be monetized.
  - **Why**: Accessibility is a right, not premium.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No hidden fees or misleading ads**: Ads must be clearly marked. No fake close buttons or hidden costs.
  - **Why**: Users distrust deceptive practices.
  - **Source**: App Store Review Guidelines, verified 2026-12-05
  - **Scope**: [ios]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
