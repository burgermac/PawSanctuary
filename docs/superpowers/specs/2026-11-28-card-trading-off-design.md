# Card trading off for launch (design)

Approved by the owner, 28 Nov 2026. Answers Q23 with option (b).

**Intent.** Launch with card trading off. Trading would store both players' Game Center id and display name in a public CloudKit database, and the code warns a signed-in iCloud user could forge a trade (`CardTrading.swift`, setup note 5). Keep the code so it can be turned on later.

**Goals.** With the switch off: no trading UI, no Game Center sign-in from the card album, no CloudKit trade call, no trade can be sent, fetched or claimed. Converting duplicates to Stars still works.

**Non-goals.** No remote or runtime toggle. No save-format change (stored trade fields are kept as they are). No deleting trading code. No privacy-manifest, CloudKit or Game Center entitlement change.

**Approaches.** (1) One compile-time setting that gates screens, view model and CloudKit: chosen. (2) Hide the buttons only: the trading code could still run. (3) Delete the code: turning trading on would mean rebuilding it. (4) "Coming soon" screen: advertises a feature that may not ship; App Review may read it as unfinished. (A remote toggle was ruled out: it could turn on data collection that has not been declared.)

**Design.** `cardTradingEnabled = false` at the bottom of `AnimalSpecies.swift`. Off: the album shows the Albums and Duplicates tabs only, duplicate tiles have no Send button, two lines of copy drop the mention of friends and trading.

**Turning it on later** also needs: the privacy declarations (player name and id), `CardTrade` security roles, and a two-account test.
