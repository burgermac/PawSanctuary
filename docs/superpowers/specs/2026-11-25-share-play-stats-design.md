# Send my play stats (Triage row 12, option B)

**Status: built, switched off pending `docs/privacy/cloudkit-setup.md`.**

## Changes approved by the owner (30 Dec 2026)
- While sending is off, the profile shows only the privacy policy row, and the manifest, policy and App Store answers declare nothing. A test ties them to the switch.
- The policy no longer describes card trading or Game Center sign-in, which are off for launch (Q23).
- All visits to the screen share one sender, so a delete and a send cannot overlap and lose a reference.

## Owner's decisions (25 Nov 2026)
- Option B. "Above all else, I want to be on the right side of Apple's privacy policy requirements."
- Data goes to the developer, not to a recipient the player picks.
- Direct send with no player email; **CloudKit**.
- A new contact address, to be created.

## Approaches
1. iOS share sheet: built first, rejected (the player picks the recipient).
2. Pre-filled email: rejected (shows the player's address).
3. Small Cloudflare service: no player ID needed, but a third party and another account.
4. **CloudKit (chosen):** Apple only. Needs the paid developer membership; senders must be signed in to iCloud; Apple stamps records with an app-specific user ID.

## Rules the build follows
- Nothing is sent unless the player taps Send. No queue, retry, prompt or reward.
- The screen shows the report; that same string is the one field uploaded. The screen also names the time and user ID CloudKit adds.
- Fixed list of report fields. No names, email, device IDs, play dates, purchases or currency balances.
- The player can delete reports sent from their device (references kept in `UserDefaults`, saved before upload).
- Once sending is on, declare the data (linked, not tracking) rather than rely on Apple's optional-disclosure exception.
- Privacy policy readable in the app; `docs/privacy/privacy-policy.md` is the copy to host. A test keeps them identical.
- **Ships off.** No iCloud entitlement yet (a free account can't sign it), and `CKContainer` is not touched while off. Read access must be locked down before switching on.
- No persisted-shape change.

## Out of scope
Automatic analytics, A/B tests, remote tuning, new counters, AdMob, changing card trading.
