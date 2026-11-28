# Switching on "Send my play stats" (CloudKit)

Sending ships **off** (`PlayStatsDelivery.isEnabled = false`). Do these in order. Steps 1 and 5-7 are the owner's; Claude can make the project edits.

1. **Join the Apple Developer Program** (paid, yearly). Free developer accounts can't use iCloud.
2. **Add the iCloud > CloudKit capability** in Xcode (container `iCloud.<app bundle ID>`). Not added yet on purpose: a free account can't sign it, which would break device builds. The Debug and Release bundle IDs in the project differ for some platforms; confirm one container is used.
3. **Deal with card trading first.** The same capability lets card trading reach CloudKit, which sends Game Center IDs and display names. The privacy file already declares User ID, but check the policy wording, test trading, lock down who can read `CardTrade` records (the same default applies), and make sure you can find and delete a player's trade records. Or keep trading switched off.
4. **Create the record type** in the *development* environment: `PlayStatsReport` with one String field, `report`. Add a queryable index on `recordName` so you can list reports in CloudKit Console.
5. **Lock down who can read it** (CloudKit Console > Schema > Security Roles). Older third-party write-ups say the defaults let anyone read public records, even without signing in; check what the console shows now. For `PlayStatsReport` set:
   - World: no permissions
   - Authenticated: Create only
   - Creator: Read and Write (so a player can delete their own report)
6. **Prove it works before going further.** With sending enabled in a development build, use two different iCloud accounts. Account A can send and delete its own report. Account B, and a signed-out device, must not be able to read, change or delete A's. One developer has reported permission changes not taking visible effect, so don't skip this. You can still read reports in CloudKit Console as the developer.
7. **Deploy the schema and security roles to production**, and repeat the check on a TestFlight build. TestFlight uses production.
8. Set `PlayStatsDelivery.isEnabled = true` and update `testSendingShipsSwitchedOff`.

## Reading and deleting reports
CloudKit Console > your container > Production > Public Database > Records > `PlayStatsReport`. At least once a month, delete reports older than 12 months, including any copies you made. To honor a deletion request, find the record by its reference number (the record name).
