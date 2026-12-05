# Google Play Policy Checklist

**Scope**: [android] [compliance] [flutter]

**Last Verified**: 2026-12-05

---

## Target & Minimum SDK Levels

- **Target API level**: 34 or higher (current Android version at time of review; Google requires apps target recent API level).
  - **Why**: Ensures compatibility with latest Android security and features; Google Play requires this.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/11926913 (Target API level requirements), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Minimum API level**: 21 (Android 5.0) or higher is recommended for new apps.
  - **Why**: Excludes very old devices; reduces maintenance burden.
  - **Source**: Google Play Best Practices, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Permissions

- **Request only necessary permissions**: Every permission must have a clear user-facing reason.
  - **Why**: Users distrust apps that overreach; Google may reject overly permissive apps.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/9047038 (Permissions), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Camera, location, contacts, SMS, files**: Justify each. Explain in-app why the permission is needed.
  - **Why**: Users must understand data usage.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Data & Privacy

- **Privacy policy**: Required for all apps collecting or sharing user data. Must be accessible from app and Play Store listing.
  - **Why**: Users must know what data is collected and how it's used.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/10787469 (Privacy Policy), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Data Safety form**: Truthfully declare all data collected, shared, retained, purposes, and retention periods.
  - **Why**: Transparency; Google uses this to verify privacy policy accuracy.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/10787469 (Data Safety), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **In-app account deletion**: If app allows user accounts, users must be able to delete their account in-app (not just contact support).
  - **Why**: GDPR/CCPA compliance; user control.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/10787469, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## In-App Purchases & Billing

- **Google Play Billing Library**: All purchases must use Google Play's official billing (not external payment methods).
  - **Why**: Google policy; users expect billing to go through Play Store.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/1153479 (Billing), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Subscription cancellation**: Users must be able to cancel subscriptions in-app or on Play Store (not by emailing support).
  - **Why**: User control; easier customer service.
  - **Source**: Google Play Billing Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Clear pricing and terms**: Before purchase, clearly show price, what's included, subscription length, and cancellation terms.
  - **Why**: Prevents disputes; transparency.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Content & User-Generated Content

- **Content rating**: All apps must have an IARC (International Age Rating Coalition) rating (Everyone, Teen, Mature, etc.).
  - **Why**: Protects children; transparency.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/188189 (Content Rating), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **User-generated content**: If users can post content, app must have moderation or user-reporting mechanisms. No illegal content tolerated.
  - **Why**: Legal liability; prevents abuse.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Sign-In & Authentication

- **Sign-in options**: If app requires sign-in, offer standard options (Google Sign-In, Facebook, biometric). No blocked alternatives.
  - **Why**: Users expect standard options; app shouldn't force proprietary sign-in.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Sign-in not required unless core**: Don't require sign-in for basic app functionality. Only require it for account-specific features.
  - **Why**: Users distrust apps that overreach; reduces friction.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Prohibited Behavior

- **No malware, spyware, phishing**: App must not attempt credential theft, unauthorized access, or hidden data collection.
  - **Why**: Security; Google scans all apps.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/9888379 (Malware Policy), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No monetizing accessibility features**: Don't monetize accessibility APIs (screen readers, switch access).
  - **Why**: Accessibility is a right, not a premium feature.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **No ad injection or deceptive ads**: Ads must be clearly marked as ads. No hidden ads or fake buttons.
  - **Why**: Users distrust deceptive practices.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Metadata & Store Listing

- **App name, description, screenshots**: Truthfully represent app functionality. No misleading claims.
  - **Why**: Users must know what they're downloading.
  - **Source**: Google Play Policy, verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Screenshots and promo images**: Follow Google Play size/format guidelines. Show real app UI, not fake promises.
  - **Why**: Users see these first; must be accurate.
  - **Source**: https://support.google.com/googleplay/android-developer/answer/1078870 (Graphic Assets), verified 2026-12-05
  - **Scope**: [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
