# App Store privacy checklist

Prepared 25 Nov 2026 from Apple's [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) and [Review Guidelines 5.1](https://developer.apple.com/app-store/review/guidelines/#privacy). Not legal advice. Apple changes these pages, so re-read them before submitting.

## Why we declare the sent stats
Apple lets some optional, user-submitted data go undeclared only if **all** its conditions are met. One is that the user's name or account name is shown on the submission form. PawSanctuary has no accounts, so we do not rely on that exception. We declare the data.

## Answers for App Store Connect > App Privacy

### Launch build: sending off, card trading off
**Do you collect data?** No, as long as nothing in the "before any of these ship" list below is in the build. This matches the empty list in `PawSanctuary/PrivacyInfo.xcprivacy`.

### Once sending is switched on
**Do you collect data?** Yes.

| Data type | Purpose | Linked to the user | Used for tracking |
|---|---|---|---|
| Usage Data > Product Interaction | Analytics | Yes | No |
| User Content > Gameplay Content | Analytics | Yes | No |
| Identifiers > User ID | Analytics, App Functionality | Yes | No |

CloudKit stamps each record with an app-specific user record ID, so the data is declared as linked. These match the manifest block in `cloudkit-setup.md`, which goes in when sending is switched on. Privacy emails players send from outside the app are not listed. If you add an in-app contact or feedback form, add Contact Info and Customer Support.

## Before submitting
- [ ] Only if sending will be on: finish `cloudkit-setup.md`, including the two-account read test.
- [ ] Make a contact email, set `PrivacyContact.email` (`PawSanctuary/PrivacyPolicy.swift`) and regenerate `privacy-policy.md` to match (a test checks it).
- [ ] Read the policy and agree to its promises, especially **deleting privacy messages (and, once sending is on, reports) within 12 months**. That is a real task for you.
- [ ] Host `docs/privacy/privacy-policy.md` at a public web address and enter it as the Privacy Policy URL.
- [ ] Give the App Store listing a working support link with a way to contact you.
- [ ] Do not choose the Kids Category, and do not describe the game as being for children. The art style may still appeal to children, which can bring children's privacy law (such as COPPA) into play whatever the policy says. Get legal advice if unsure.
- [ ] Once sending is on, use reports only to improve the game. Another use needs fresh consent (5.1.2(ii)). Do not use the user ID to build player profiles.

## Update the policy, manifest and answers BEFORE any of these ship
- **AdMob.** Google's SDK collects data of its own. Expect new data types, possibly tracking and the App Tracking Transparency prompt, and consent for some regions. The policy currently says there is no advertising software.
- **Card trading** (`cardTradingEnabled`, off for launch). It stores both players' Game Center IDs and display names in CloudKit and signs players in to Game Center. Declare User ID and Name, and add it to the policy.
- **Downloaded event data** (task 7.2). Check what the host logs, and mention the download in the policy.
- **Any new line in the report**, or anything sent automatically.
