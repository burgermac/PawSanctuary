//
//  AnimalSpecies.swift  —  Data models & constants
//  PawSanctuary
//

import SwiftUI
import UIKit

// ============================================================
// MARK: - ANIMAL SPECIES
// ============================================================

enum AnimalSpecies: String, CaseIterable, Codable {
    // rawValues are unchanged — existing saves and ChainIDs stay valid.
    // Each case maps to a new animal family; the family name is in `name`.
    case dog, cat, rabbit, bird, hamster, turtle, fox, owl
    case fish, lizard, ferret, parrot, pony, hedgehog, guineaPig

    /// Family display name (shown in the chain list and MergeProgressionView).
    var name: String {
        switch self {
        case .dog:       return "Canines"
        case .cat:       return "Felines"
        case .rabbit:    return "Lagomorphs"
        case .bird:      return "Avians"
        case .hamster:   return "Rodents"
        case .turtle:    return "Reptiles"
        case .fox:       return "Cervids"
        case .owl:       return "Ursids"
        case .fish:      return "Aquatics"
        case .lizard:    return "Amphibians"
        case .ferret:    return "Marsupials"
        case .parrot:    return "Primates"
        case .pony:      return "Equines"
        case .hedgehog:  return "Pachyderms"
        case .guineaPig: return "Bovines"
        }
    }

    /// SF Symbol used as the icon on board tiles for each family.
    var sfSymbol: String {
        switch self {
        case .dog:       return "dog.fill"
        case .cat:       return "cat.fill"
        case .rabbit:    return "hare.fill"
        case .bird:      return "bird.fill"
        case .hamster:   return "pawprint.fill"
        case .turtle:    return "lizard.fill"
        case .fox:       return "leaf.fill"
        case .owl:       return "pawprint.circle.fill"
        case .fish:      return "fish.fill"
        case .lizard:    return "tortoise.fill"
        case .ferret:    return "figure.walk"
        case .parrot:    return "figure.arms.open"
        case .pony:      return "hare.fill"
        case .hedgehog:  return "circle.hexagongrid.fill"
        case .guineaPig: return "horn.blast.fill"
        }
    }

    /// Per-family tint colour so each chain is visually distinct.
    var tintColor: Color {
        switch self {
        case .dog:       return Color(red: 0.60, green: 0.40, blue: 0.20)  // warm brown — Canines
        case .cat:       return Color(red: 0.50, green: 0.50, blue: 0.55)  // slate — Felines
        case .rabbit:    return Color(red: 0.90, green: 0.75, blue: 0.65)  // dusty pink — Lagomorphs
        case .bird:      return Color(red: 0.25, green: 0.55, blue: 0.90)  // sky blue — Avians
        case .hamster:   return Color(red: 0.95, green: 0.70, blue: 0.30)  // amber — Rodents
        case .turtle:    return Color(red: 0.75, green: 0.25, blue: 0.20)  // brick red — Reptiles
        case .fox:       return Color(red: 0.35, green: 0.60, blue: 0.30)  // forest green — Cervids
        case .owl:       return Color(red: 0.55, green: 0.38, blue: 0.22)  // bark brown — Ursids
        case .fish:      return Color(red: 0.20, green: 0.60, blue: 0.80)  // ocean blue — Aquatics
        case .lizard:    return Color(red: 0.30, green: 0.65, blue: 0.50)  // swamp green — Amphibians
        case .ferret:    return Color(red: 0.75, green: 0.42, blue: 0.62)  // dusty rose — Marsupials
        case .parrot:    return Color(red: 0.58, green: 0.32, blue: 0.70)  // plum — Primates
        case .pony:      return Color(red: 0.65, green: 0.48, blue: 0.28)  // tan — Equines
        case .hedgehog:  return Color(red: 0.50, green: 0.48, blue: 0.55)  // grey-purple — Pachyderms
        case .guineaPig: return Color(red: 0.70, green: 0.52, blue: 0.18)  // golden — Bovines
        }
    }

    // MARK: Phase 3 — per-family spawner & sub-object data

    /// Display name of the family-specific spawner object on the board.
    var spawnerName: String {
        switch self {
        case .dog:       return "Antique Dog House"
        case .cat:       return "Scratching Post"
        case .rabbit:    return "Garden Hutch"
        case .bird:      return "Decorative Birdhouse"
        case .hamster:   return "Wooden Burrow"
        case .turtle:    return "Heated Rock"
        case .fox:       return "Forest Thicket"
        case .owl:       return "Hollow Log"
        case .fish:      return "Coral Reef"
        case .lizard:    return "Lily Pad"
        case .ferret:    return "Eucalyptus Branch"
        case .parrot:    return "Tropical Tree"
        case .pony:      return "Stable Gate"
        case .hedgehog:  return "Watering Hole"
        case .guineaPig: return "Rustic Milk Pail"
        }
    }

    /// SF Symbol used to represent the family spawner on the board.
    var spawnerSFSymbol: String {
        switch self {
        case .dog:       return "house.fill"
        case .cat:       return "rectangle.split.3x1.fill"
        case .rabbit:    return "leaf.fill"
        case .bird:      return "bird.fill"
        case .hamster:   return "tunnel.fill"
        case .turtle:    return "oval.fill"
        case .fox:       return "tree.fill"
        case .owl:       return "tree.fill"
        case .fish:      return "water.waves"
        case .lizard:    return "leaf.circle.fill"
        case .ferret:    return "tree.fill"
        case .parrot:    return "tree.circle.fill"
        case .pony:      return "door.garage.closed"
        case .hedgehog:  return "drop.circle.fill"
        case .guineaPig: return "bucket.fill"
        }
    }

    /// The 12 unique tier names for this family, index 0 (smallest) through 11 (top tier).
    ///
    /// Four conceptual eras of three. Phase 2b dropped the fourth era of five
    /// (old indices 9–11) because Phase 2's tuning capped order tiers at 9 against
    /// a 15-tier chain, leaving the top six stages outside the order economy
    /// entirely. At 12 tiers the top item costs 2,048 kibble rather than 16,384 —
    /// about 2.7 days of total income instead of 22 — so it is orderable again.
    var tierNames: [String] {
        switch self {
        case .dog:       return ["Pup", "Kit", "Houndling",
                                 "Terrier", "Spaniel", "Scout",
                                 "Retriever", "Shepherd", "Husky",
                                 "Dire Wolf", "Mythic", "Primordial"]
        case .cat:       return ["Kitten", "Tabby", "Kit",
                                 "Ocelot", "Bobcat", "Lynx",
                                 "Puma", "Jaguar", "Leopard",
                                 "Sabertooth", "Sovereign", "Apex"]
        case .rabbit:    return ["Bunny", "Cottontail", "Rex",
                                 "Angora", "Lop", "Harlequin",
                                 "Hare", "Jackrabbit", "Snow",
                                 "Desert", "Patagonian", "Mara"]
        case .bird:      return ["Hatchling", "Chick", "Fluff",
                                 "Sparrow", "Finch", "Starling",
                                 "Pigeon", "Magpie", "Jay",
                                 "Eagle", "Vulture", "Condor"]
        case .hamster:   return ["Mouse", "Hamster", "Gerbil",
                                 "Chipmunk", "Squirrel", "Rat",
                                 "Chinchilla", "Degu", "Beaver",
                                 "Muskrat", "Porcupine", "Capybara"]
        case .turtle:    return ["Hatch", "Gecko", "Anole",
                                 "Skink", "Racer", "Whiptail",
                                 "Iguana", "Monitor", "Tegu",
                                 "Boa", "Caiman", "Komodo Dragon"]
        case .fox:       return ["Fawn", "Muntjac", "Roe",
                                 "Fallow", "Chital", "Sika",
                                 "Caribou", "Reindeer", "Deer",
                                 "Sambar", "Pere David", "Moose"]
        case .owl:       return ["Cub", "Sun", "Sloth",
                                 "Spectacled", "Moon", "Black",
                                 "Panda", "Cinnamon", "Glacier",
                                 "Polar", "Ancient", "Behemoth"]
        case .fish:      return ["Guppy", "Tetra", "Minnow",
                                 "Clown", "Perch", "Bass",
                                 "Mackerel", "Tuna", "Salmon",
                                 "Shark", "Hammerhead", "Whale Shark"]
        case .lizard:    return ["Tadpole", "Froglet", "Newt",
                                 "Tree Frog", "Poison", "Reed",
                                 "Bullfrog", "Toad", "Horned",
                                 "Hellbender", "Giant", "Goliath"]
        case .ferret:    return ["Joey", "Quokka", "Honey",
                                 "Potoroo", "Bandicoot", "Bilby",
                                 "Wallaby", "Pademelon", "Tree",
                                 "Koala", "Macropod", "Red Kangaroo"]
        case .parrot:    return ["Marmoset", "Tamarin", "Pygmy",
                                 "Squirrel", "Capuchin", "Owl",
                                 "Macaque", "Langur", "Guenon",
                                 "Chimpanzee", "Orangutan", "Gorilla"]
        case .pony:      return ["Foal", "Pony", "Shetland",
                                 "Donkey", "Mule", "Burro",
                                 "Mustang", "Arabian", "Paint",
                                 "Zebra", "Quagga", "Giraffe"]
        case .hedgehog:  return ["Piglet", "Warthog", "Peccary",
                                 "Tapir", "Boar", "Babirusa",
                                 "Hippo", "Pygmy", "Rhino",
                                 "Seal", "African", "Mammoth"]
        case .guineaPig: return ["Calf", "Heifer", "Oxen",
                                 "Steer", "Bull", "Zebu",
                                 "Bison", "Yak", "Muskox",
                                 "Buffalo", "Aurochs", "Titan"]
        }
    }

    // MARK: Illustrated art (Animals.xcassets)

    /// The `Assets.xcassets/Animals` imageset name for this species' art at
    /// `tier`: `animal_<family>_<species>_tier<NN>_<tiername>`, e.g.
    /// `animal_canines_dog_tier06_retriever`. Derived, not stored — every
    /// component (`name`, `rawValue`, `tierNames`) already lives on this enum,
    /// so a parallel lookup table would just be a second place for the same
    /// data to drift out of sync. Verified against all 180 delivered assets
    /// (19 Aug 2026) with zero exceptions, including multi-word tier names
    /// ("Dire Wolf" -> "dire_wolf", "Komodo Dragon" -> "komodo_dragon").
    /// `nil` only if `tier` is out of range for this species.
    func assetName(tier: Int) -> String? {
        guard tierNames.indices.contains(tier) else { return nil }
        let tierSlug = tierNames[tier].lowercased().replacingOccurrences(of: " ", with: "_")
        return "animal_\(name.lowercased())_\(rawValue.lowercased())_tier\(String(format: "%02d", tier))_\(tierSlug)"
    }

    /// The real illustrated art for this species/tier, or `nil` if it hasn't
    /// been delivered yet — callers must fall back to the SF Symbol
    /// placeholder in that case. Checked at call time via the asset catalog
    /// rather than against a hand-maintained "which assets exist" table:
    /// today's delivery covers all 15 species x 12 tiers, but a table would
    /// still need updating by hand every time art is revised or replaced,
    /// and a forgotten update would silently keep showing stale/missing art
    /// with no build-time signal. This way, dropping a new or replaced PNG
    /// into Assets.xcassets under the same name is picked up automatically.
    func artImage(tier: Int) -> Image? {
        guard let name = assetName(tier: tier) else { return nil }
        return ArtImageCache.image(named: name)
    }

    // MARK: Illustrated art (Assets.xcassets/SubObjects)

    /// The `Assets.xcassets/SubObjects` imageset name for this species' sub-object
    /// art at `tier` (0-3): `subobject_<family>_<species>_t<NN>_<itemname>`, e.g.
    /// `subobject_canines_dog_t01_bone`. `itemName` is the chain tier's display
    /// name (`ChainTier.name`, e.g. "Bone") — sub-object item names live in
    /// `ContentRegistry.makeSubObjectChain`, not on this enum, so the caller
    /// passes it in rather than this method duplicating that list. Verified
    /// against all 60 delivered assets (21 Aug 2026) with zero exceptions —
    /// note the species segment is `rawValue` as delivered (not lowercased), so
    /// `guineaPig` keeps its capital P here unlike the all-lowercase Animals form.
    func subObjectAssetName(tier: Int, itemName: String) -> String {
        let itemSlug = itemName.lowercased().replacingOccurrences(of: " ", with: "_")
        return "subobject_\(name.lowercased())_\(rawValue)_t\(String(format: "%02d", tier))_\(itemSlug)"
    }

    /// The real illustrated art for this species' sub-object at `tier`, or `nil`
    /// if it hasn't been delivered yet — callers fall back to the SF Symbol
    /// placeholder in that case, same as `artImage(tier:)`.
    func subObjectArtImage(tier: Int, itemName: String) -> Image? {
        ArtImageCache.image(named: subObjectAssetName(tier: tier, itemName: itemName))
    }

    // MARK: Illustrated art (Assets.xcassets/Superpowers)

    /// The `Assets.xcassets/Superpowers` imageset name for this species' superpower
    /// badge: `superpower_<family>_<species>_<item>`, e.g. `superpower_canines_dog_fetch`.
    /// `itemName` is the ability's display name (`Superpower.name`, e.g. "Fetch!") —
    /// `Superpower` lives in SuperpowerSystem.swift, not on this enum, so the
    /// caller passes it in, same reasoning as `subObjectAssetName`. Punctuation is
    /// stripped the same way the delivered asset names strip it (e.g. "Fetch!" ->
    /// "fetch"). Verified against all 15 delivered assets (21 Aug 2026) with zero
    /// exceptions; species segment is `rawValue` as delivered (not lowercased),
    /// same as SubObjects — `guineaPig` keeps its capital P.
    func superpowerAssetName(itemName: String) -> String {
        let itemSlug = itemName.lowercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .replacingOccurrences(of: " ", with: "_")
        return "superpower_\(name.lowercased())_\(rawValue)_\(itemSlug)"
    }

    /// The real badge icon for this species' superpower, or `nil` if it hasn't
    /// been delivered yet. Used both as a UI badge (unlock banner, board-tile
    /// badge) and — for Active superpowers only, via `MergeChain.artImage(forTier:)`
    /// on the single-tier `.superpower` chain — as the draggable board-piece art.
    func superpowerBadgeImage(itemName: String) -> Image? {
        ArtImageCache.image(named: superpowerAssetName(itemName: itemName))
    }

    // MARK: Illustrated art (Assets.xcassets/SpecialSpawners)

    /// The `Assets.xcassets/SpecialSpawners` imageset name for this species'
    /// Family Spawner: `spawner_<family>_<species>`, e.g. `spawner_felines_cat`.
    /// No tier or item-name component — one spawner image per species, not per
    /// tier. Species segment is `rawValue` as delivered (not lowercased), same
    /// as SubObjects/Superpowers — `guineaPig` keeps its capital P.
    var spawnerAssetName: String { "spawner_\(name.lowercased())_\(rawValue)" }

    /// The real spawner tile art for this species, or `nil` if not delivered —
    /// callers fall back to `spawnerSFSymbol` in that case. As of this delivery
    /// (22 Aug 2026) 14 of 15 are present; `dog`'s asset is missing despite the
    /// delivery manifest claiming it was pre-existing (verified absent from the
    /// asset catalog), so it resolves `nil` and falls back like any other
    /// not-yet-delivered species until the real file shows up.
    var spawnerArtImage: Image? {
        ArtImageCache.image(named: spawnerAssetName)
    }
}

// ============================================================
// MARK: - RESCUE STAGE
// ============================================================

enum RescueStage: Int, CaseIterable, Codable {
    // 9-stage chain — .stray removed; tier names are now per-family (see AnimalSpecies.tierNames).
    // rawValues 1-9 so tierIndex = rawValue - 1 maps to 0-based position in tierNames array.
    case rescued      = 1   // taken into shelter
    case groomed              // cleaned & health-checked
    case vaccinated           // immunised
    case trained              // basic commands mastered
    case foster               // living with a foster family
    case adopted              // placed in a permanent home
    case bondedPair           // inseparable with another adopted animal
    case communityFav         // celebrated local hero
    case ambassador           // top tier – sanctuary ambassador

    /// Full display name — used as fallback in quest descriptions when no tierNames override exists.
    var label: String {
        switch self {
        case .rescued:      return "Rescued"
        case .groomed:      return "Groomed"
        case .vaccinated:   return "Vaccinated"
        case .trained:      return "Trained"
        case .foster:       return "Foster"
        case .adopted:      return "Adopted"
        case .bondedPair:   return "Bonded Pair"
        case .communityFav: return "Community Fav"
        case .ambassador:   return "Ambassador"
        }
    }

    /// Short label that fits inside a 62 pt board cell.
    var shortLabel: String {
        switch self {
        case .rescued:      return "Rescued"
        case .groomed:      return "Groomed"
        case .vaccinated:   return "Vacc'd"
        case .trained:      return "Trained"
        case .foster:       return "Foster"
        case .adopted:      return "Adopted"
        case .bondedPair:   return "Bonded"
        case .communityFav: return "Comm. Fav"
        case .ambassador:   return "Ambass."
        }
    }

    /// Distinct colour for each stage — orange → gold progression.
    var color: Color {
        switch self {
        case .rescued:      return .orange
        case .groomed:      return .blue
        case .vaccinated:   return Color(red: 0.10, green: 0.70, blue: 0.70) // teal
        case .trained:      return Color(red: 0.60, green: 0.30, blue: 0.85) // purple
        case .foster:       return Color(red: 0.80, green: 0.55, blue: 0.10) // amber
        case .adopted:      return .green
        case .bondedPair:   return Color(red: 0.90, green: 0.35, blue: 0.60) // rose
        case .communityFav: return Color(red: 0.95, green: 0.50, blue: 0.10) // coral
        case .ambassador:   return Color(red: 0.95, green: 0.80, blue: 0.10) // gold
        }
    }

    /// SF Symbol representing this stage (used in quest icons).
    var sfSymbol: String {
        switch self {
        case .rescued:      return "heart.fill"
        case .groomed:      return "scissors"
        case .vaccinated:   return "cross.circle.fill"
        case .trained:      return "star.circle.fill"
        case .foster:       return "house.fill"
        case .adopted:      return "checkmark.circle.fill"
        case .bondedPair:   return "person.2.fill"
        case .communityFav: return "crown.fill"
        case .ambassador:   return "medal.fill"
        }
    }

    var next: RescueStage? { RescueStage(rawValue: rawValue + 1) }

    /// 0-based tier index in the generalized chain model (rescued = 0 … ambassador = 8).
    var tierIndex: Int { rawValue - 1 }
}

// ============================================================
// MARK: - PRODUCER TILES
// ============================================================

/// Three-tier merge chain for producer tiles.
/// Two of the same level merge into the next level, Travel Town-style.
enum ProducerLevel: Int, CaseIterable, Codable {
    // Animal rescue producers (merge chain: rescueCrate → shelterPod → fosterHome)
    case rescueCrate = 1   // produces tier 0 (Rescued),  30 s cooldown
    case shelterPod        // produces tier 1 (Groomed),  45 s cooldown
    case fosterHome        // produces tier 2 (Vaccinated), 60 s cooldown

    // Supply producers (Phase 2) — each targets one specific chain; rawValues 10+ avoid
    // colliding with future animal-tier additions and make saves forward-compatible.
    case groomingBox = 10  // produces supply.grooming tier 0, 25 s cooldown, no merge-up
    case feedBox     = 11  // produces supply.food     tier 0, 25 s cooldown, no merge-up
    case shelterBox  = 12  // produces supply.shelter  tier 0, 25 s cooldown, no merge-up

    // Phase 3 — per-family spawner. Uses ProducerTile.species to identify which family.
    // Does NOT appear in the shop (isShopProducer is false) or in the shared per-level
    // producerStorage/overflowProducerStorage — it has its own per-species storage,
    // InventoryStore.familySpawnerStorage, since every family shares this one rawValue.
    case familySpawner = 20

    // Cards and chests stage 3 (specs/Spec_CardsAndChests.md §4.2) — a bought chest becomes
    // a spawner: tap, one kibble piece lands on the board, a charge burns, the tile vanishes
    // at zero. Free to tap, no cooldown. Nothing sells it yet (stage 4 adds the Dog Tag rungs).
    case kibbleCrate = 30

    /// True only for supply producers sold in the Dog Tag shop.
    /// Rescue-tier producers (rescueCrate/shelterPod/fosterHome) are superseded by
    /// family spawners and are excluded; family spawners are earned via the map.
    var isShopProducer: Bool {
        switch self {
        case .groomingBox, .feedBox, .shelterBox: return true
        default: return false
        }
    }

    var displayName: String {
        switch self {
        case .rescueCrate:  return "Rescue Crate"
        case .shelterPod:   return "Shelter Pod"
        case .fosterHome:   return "Foster Home"
        case .groomingBox:  return "Grooming Box"
        case .feedBox:      return "Feed Station"
        case .shelterBox:   return "Supply Crate"
        case .familySpawner: return "Family Spawner"  // display name resolved per-species at call site
        case .kibbleCrate:  return "Kibble Crate"
        }
    }
    var sfSymbol: String {
        switch self {
        case .rescueCrate:  return "shippingbox.fill"
        case .shelterPod:   return "building.2.fill"
        case .fosterHome:   return "house.and.flag.fill"
        case .groomingBox:  return "comb.fill"
        case .feedBox:      return "bag.fill"
        case .shelterBox:   return "bed.double.fill"
        case .familySpawner: return "house.fill"      // overridden per-species at call site
        case .kibbleCrate:  return "shippingbox.fill"
        }
    }
    var cooldown: Double {
        switch self {
        case .rescueCrate:  return 30; case .shelterPod: return 45; case .fosterHome: return 60
        case .groomingBox, .feedBox, .shelterBox: return 25
        case .familySpawner: return familySpawnerCooldownSeconds
        case .kibbleCrate:   return 0
        }
    }
    /// The chain category this producer emits into.
    var targetCategory: ChainCategory {
        switch self {
        case .rescueCrate, .shelterPod, .fosterHome, .familySpawner: return .animal
        case .groomingBox, .feedBox, .shelterBox:                     return .supply
        case .kibbleCrate:                                            return .currency
        }
    }
    /// When non-nil, the producer always emits from this specific chain (supply producers).
    /// When nil, a random unlocked chain in `targetCategory` is chosen (animal producers).
    /// Family spawners resolve their chain from ProducerTile.species at the call site.
    var targetChainID: ChainID? {
        switch self {
        case .groomingBox:  return ContentRegistry.groomingChainID
        case .feedBox:      return ContentRegistry.foodChainID
        case .shelterBox:   return ContentRegistry.shelterChainID
        case .kibbleCrate:  return ContentRegistry.kibbleCurrencyChainID
        default:            return nil
        }
    }
    /// The tier (0-based) of the item this producer emits.
    var startTier: Int {
        switch self {
        case .rescueCrate: return 0; case .shelterPod: return 1; case .fosterHome: return 2
        case .groomingBox, .feedBox, .shelterBox, .familySpawner: return 0
        case .kibbleCrate: return kibbleCrateTier
        }
    }
    var tintColor: Color {
        switch self {
        case .rescueCrate:  return Color(red: 0.60, green: 0.40, blue: 0.20)
        case .shelterPod:   return Color(red: 0.30, green: 0.50, blue: 0.75)
        case .fosterHome:   return Color(red: 0.25, green: 0.60, blue: 0.40)
        case .groomingBox:  return Color(red: 0.25, green: 0.65, blue: 0.60)
        case .feedBox:      return Color(red: 0.80, green: 0.55, blue: 0.18)
        case .shelterBox:   return Color(red: 0.65, green: 0.48, blue: 0.30)
        case .familySpawner: return Color(red: 0.50, green: 0.40, blue: 0.70)
        case .kibbleCrate:  return Color(red: 0.88, green: 0.62, blue: 0.20)
        }
    }
    /// Cost in Dog Tags to buy this producer from the shop (supply/family producers: 0).
    var dogTagCost: Int {
        switch self {
        case .rescueCrate: return 5; case .shelterPod: return 15; case .fosterHome: return 30
        case .groomingBox, .feedBox, .shelterBox, .familySpawner, .kibbleCrate: return 0
        }
    }
    /// Number of times this producer can fire before it disappears from the board.
    var maxCharges: Int {
        switch self {
        case .rescueCrate: return 5; case .shelterPod: return 8; case .fosterHome: return 12
        case .groomingBox, .feedBox, .shelterBox: return 6
        case .familySpawner: return 8
        case .kibbleCrate: return kibbleCrateCharges
        }
    }
    /// Next tier in the merge chain, or nil if this producer cannot be merged up.
    var next: ProducerLevel? {
        switch self {
        case .rescueCrate: return .shelterPod
        case .shelterPod:  return .fosterHome
        case .fosterHome, .groomingBox, .feedBox, .shelterBox, .familySpawner, .kibbleCrate: return nil
        }
    }

    /// Player level required before this producer's designated storage slot is available.
    var storageUnlockLevel: Int {
        switch self {
        case .rescueCrate:   return 1
        case .shelterPod:    return 4
        case .fosterHome:    return 7
        case .groomingBox:   return 15
        case .feedBox:       return 20
        case .shelterBox:    return 25
        case .familySpawner: return 1   // familySpawnerStorage has no level gate — value unused
        case .kibbleCrate:   return 1
        }
    }
}

struct ProducerTile: Identifiable, Equatable, Codable {
    var id: UUID
    var level: ProducerLevel

    /// Wall-clock time this producer's cooldown finishes; a time already in the
    /// past (default `.distantPast`) means ready. Replaces a `cooldownRemaining:
    /// Double` that used to be decremented by hand every second in
    /// `MergeBoardViewModel.tickProducers` — that mattered because `board` is a
    /// plain array on an `@Observable` class, so ticking down a stored countdown
    /// on any *one* producer forced every one of the 63 board cells to
    /// re-render every second, all session, for as long as any non-family-
    /// spawner producer was cooling down (i.e. most of an active session).
    /// Deriving the countdown from a fixed timestamp instead means advancing
    /// time — including catching up after the app was backgrounded — is just
    /// "compare to `Date()`": no per-second board mutation, and no special-
    /// cased offline-progress math either.
    var readyAt: Date = .distantPast
    var chargesRemaining: Int
    /// Non-nil for `.familySpawner` tiles; identifies which family's animal chain this spawner produces.
    var species: AnimalSpecies?

    /// Wall-clock time an active Speed Burst ends; nil (or already past) means
    /// no burst is running. `applySpeedBurst(duration:)` folds the burst's 2x
    /// cooldown rate into `readyAt` in closed form at the moment the burst
    /// starts, for the same reason `readyAt` itself exists — see its doc
    /// comment. Re-applying a burst while one is already active (stacking two
    /// power-ups on the same tile inside the same short window) recomputes
    /// from the then-current remaining time; that's self-consistent and never
    /// makes the cooldown worse, even though it isn't a perfectly exact model
    /// of two overlapping acceleration windows — a rare enough edge case that
    /// the simplification isn't worth the extra bookkeeping.
    var speedBurstEndsAt: Date? = nil
    var nextDropGuaranteedHighTier: Bool = false

    /// Family spawners only: kibble spent at this spawner since its last cooldown
    /// began (specs/Spec_SpawnerCooldown.md). Carries the remainder over when a
    /// cooldown starts rather than resetting to zero.
    var kibbleSpentSinceCooldown: Int = 0

    /// Kibble Crates only (cards and chests stage 5): the tier of each piece this crate
    /// emits, when it differs from the level's own `startTier`. nil for every other producer
    /// and for an unsized crate (stage 3's debug grant), which keeps the level's defaults.
    var pieceTier: Int? = nil
    /// Kibble Crates only: the charges this crate started with, so its pips show its own
    /// size instead of the level's `maxCharges`. nil means the level's default.
    var capacity: Int? = nil

    /// The tier of the item this tile emits per tap.
    var emitTier: Int { pieceTier ?? level.startTier }
    /// The charges this tile started with (the pip count). Falls back to the level's default.
    var totalCharges: Int { capacity ?? level.maxCharges }

    /// A Kibble Crate of a given size, full.
    static func kibbleCrate(_ size: KibbleCrateSize) -> ProducerTile {
        var tile = ProducerTile(level: .kibbleCrate, chargesRemaining: size.charges)
        tile.pieceTier = size.tier
        tile.capacity = size.charges
        return tile
    }

    // Phase 6 — Avians Scout preview: non-nil when Scout is unlocked and a spawn has just fired.
    // true = next spawn from this tile will be a sub-object, false = animal.
    var scoutPreviewIsSubObject: Bool? = nil

    init(level: ProducerLevel, cooldownRemaining: Double = 0,
         chargesRemaining: Int? = nil, species: AnimalSpecies? = nil) {
        self.id = UUID()
        self.level = level
        self.readyAt = cooldownRemaining > 0 ? Date().addingTimeInterval(cooldownRemaining) : .distantPast
        self.chargesRemaining = chargesRemaining ?? level.maxCharges
        self.species = species
    }

    private enum CodingKeys: String, CodingKey {
        case id, level, readyAt, chargesRemaining, species, speedBurstEndsAt
        case nextDropGuaranteedHighTier, scoutPreviewIsSubObject, kibbleSpentSinceCooldown
        case pieceTier, capacity
        // Legacy keys — decode-only. Old saves persisted a hand-ticked
        // `cooldownRemaining` Double and `speedBurstActive`/`speedBurstRemaining`
        // instead of the Date-based fields above; encode(to:) never writes
        // these again, matching how v24→v25 dropped superseded reward fields
        // rather than leaving them as unused JSON (see GameStore.swift).
        case cooldownRemaining, speedBurstActive, speedBurstRemaining
    }

    // Custom codable so old saves (missing "species", or still on the legacy
    // cooldownRemaining/speedBurstActive/speedBurstRemaining shape) decode
    // cleanly. No GameStore schema version bump needed — same as the earlier
    // additions here (species, speedBurstActive, ...) — because it's handled
    // locally at this leaf type and every shape a save might carry, old or
    // new, still decodes through the existing version dispatch.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id    = try c.decode(UUID.self,          forKey: .id)
        level = try c.decode(ProducerLevel.self, forKey: .level)
        if let readyAt = try c.decodeIfPresent(Date.self, forKey: .readyAt) {
            self.readyAt = readyAt
        } else {
            let legacyRemaining = try c.decodeIfPresent(Double.self, forKey: .cooldownRemaining) ?? 0
            self.readyAt = legacyRemaining > 0 ? Date().addingTimeInterval(legacyRemaining) : .distantPast
        }
        chargesRemaining = try c.decode(Int.self, forKey: .chargesRemaining)
        species          = try c.decodeIfPresent(AnimalSpecies.self, forKey: .species)
        if let burstEndsAt = try c.decodeIfPresent(Date.self, forKey: .speedBurstEndsAt) {
            self.speedBurstEndsAt = burstEndsAt
        } else if try c.decodeIfPresent(Bool.self, forKey: .speedBurstActive) == true {
            let legacyBurstRemaining = try c.decodeIfPresent(Double.self, forKey: .speedBurstRemaining) ?? 0
            self.speedBurstEndsAt = legacyBurstRemaining > 0 ? Date().addingTimeInterval(legacyBurstRemaining) : nil
        }
        nextDropGuaranteedHighTier = try c.decodeIfPresent(Bool.self, forKey: .nextDropGuaranteedHighTier) ?? false
        scoutPreviewIsSubObject    = try c.decodeIfPresent(Bool.self, forKey: .scoutPreviewIsSubObject)
        kibbleSpentSinceCooldown   = try c.decodeIfPresent(Int.self, forKey: .kibbleSpentSinceCooldown) ?? 0
        pieceTier                  = try c.decodeIfPresent(Int.self, forKey: .pieceTier)
        capacity                   = try c.decodeIfPresent(Int.self, forKey: .capacity)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(level, forKey: .level)
        try c.encode(readyAt, forKey: .readyAt)
        try c.encode(chargesRemaining, forKey: .chargesRemaining)
        try c.encodeIfPresent(species, forKey: .species)
        try c.encodeIfPresent(speedBurstEndsAt, forKey: .speedBurstEndsAt)
        try c.encode(nextDropGuaranteedHighTier, forKey: .nextDropGuaranteedHighTier)
        try c.encodeIfPresent(scoutPreviewIsSubObject, forKey: .scoutPreviewIsSubObject)
        try c.encode(kibbleSpentSinceCooldown, forKey: .kibbleSpentSinceCooldown)
        try c.encodeIfPresent(pieceTier, forKey: .pieceTier)
        try c.encodeIfPresent(capacity, forKey: .capacity)
    }

    var isReady: Bool { readyAt <= Date() }
    /// Seconds until ready, derived live from `readyAt` — never stale, never ticked by hand.
    var cooldownRemaining: Double { max(0, readyAt.timeIntervalSinceNow) }
    /// 0 = fully charged, 1 = just fired (used to drive the cooldown ring).
    var cooldownFraction: Double {
        guard level.cooldown > 0 else { return 0 }   // a crate has no cooldown ring
        return max(0, min(1, cooldownRemaining / level.cooldown))
    }
    /// For family spawners: the animal chain this tile produces. Nil for other producer types.
    var animalChainID: ChainID? { species.map { ContentRegistry.animalChainID($0) } }

    var speedBurstActive: Bool { (speedBurstEndsAt ?? .distantPast) > Date() }
    var speedBurstRemaining: Double { max(0, (speedBurstEndsAt ?? .distantPast).timeIntervalSinceNow) }

    /// Records `cost` kibble spent at this family spawner and starts its
    /// cooldown if that crosses `familySpawnerCooldownKibble`. Returns true when
    /// a cooldown began. A zero or negative cost (a free bonus spawn) is a no-op.
    @discardableResult
    mutating func recordKibbleSpent(_ cost: Int, now: Date = Date()) -> Bool {
        guard cost > 0 else { return false }
        kibbleSpentSinceCooldown += cost
        guard kibbleSpentSinceCooldown >= familySpawnerCooldownKibble else { return false }
        kibbleSpentSinceCooldown -= familySpawnerCooldownKibble
        startCooldown(now: now)
        return true
    }

    /// Starts (or restarts) this producer's cooldown at its level's full duration.
    mutating func startCooldown(now: Date = Date()) {
        readyAt = now.addingTimeInterval(level.cooldown)
    }

    /// Folds an accelerated (2x-rate) window into `readyAt` in one step rather
    /// than needing a per-tick rate multiplier — see `speedBurstEndsAt`'s doc
    /// comment for the reasoning and the reapplication caveat. Closed form:
    /// at 2x rate, `remaining` cooldown-seconds burn down in `remaining / 2`
    /// real seconds; if that's within the burst window, that's the new ready
    /// time. Otherwise the burst only partially covers the cooldown, and the
    /// rest continues at the normal 1x rate after the burst ends.
    mutating func applySpeedBurst(duration: TimeInterval, now: Date = Date()) {
        let remaining = max(0, readyAt.timeIntervalSince(now))
        let newRemaining = remaining <= 2 * duration ? remaining / 2 : remaining - duration
        readyAt = now.addingTimeInterval(newRemaining)
        speedBurstEndsAt = now.addingTimeInterval(duration)
    }
}

// ============================================================
// MARK: - BOARD MODELS
// ============================================================

// (MergeItem removed in Phase 0 — replaced by BoardItem in ItemChain.swift.
//  AnimalSpecies / RescueStage remain as the authoring source for animal chains.)

struct GridPosition: Equatable, Hashable, Codable {
    var row: Int, col: Int
}

struct BoardCell: Identifiable, Codable {
    var position: GridPosition
    var item: BoardItem?           // a merge tile (any chain) — nil when empty or has a producer
    var producer: ProducerTile?    // a generator tile — nil when empty or has an item
    var isUnlocked: Bool

    /// Stable identity for SwiftUI's ForEach diffing — a board cell's identity is its
    /// grid position, not a per-copy UUID (which regenerated on every mutation and broke
    /// merge/unlock animations that rely on identity to interpolate between states).
    var id: GridPosition { position }

    /// A cell is empty when it holds neither an animal nor a producer.
    var isEmpty: Bool { item == nil && producer == nil }
}

// ============================================================
// MARK: - QUEST / CHALLENGE MODELS
// ============================================================

enum QuestDifficulty: String, Codable {
    case easy = "Easy", medium = "Medium", hard = "Hard", legendary = "Legendary"

    var kibbleReward: Int {
        switch self {
        case .easy:      return 2
        case .medium:    return 4
        case .hard:      return 8
        case .legendary: return 20
        }
    }
    /// Coins awarded when the player claims a completed quest of this difficulty.
    ///
    /// Rescaled in Phase 2c. Rationale: a quest spans many merges, so it should
    /// pay more than the single order it competes with for attention — a
    /// legendary quest is worth about 2.5 average orders (~400 coins each), an
    /// easy one about an eighth of that. Was 2/5/10/25, which a single tier-3
    /// order now beats several times over.
    var coinReward: Int {
        switch self {
        case .easy:      return 50
        case .medium:    return 150
        case .hard:      return 400
        case .legendary: return 1_000
        }
    }
    var color: Color {
        switch self {
        case .easy:      return .green
        case .medium:    return .orange
        case .hard:      return .red
        case .legendary: return Color(red: 0.60, green: 0.20, blue: 0.90) // deep purple-gold
        }
    }
    var isLegendary: Bool { self == .legendary }

    /// XP awarded when the player claims a quest of this difficulty.
    var xpReward: Int {
        switch self { case .easy: return 10; case .medium: return 25; case .hard: return 50; case .legendary: return 150 }
    }
}

enum QuestGoal: Codable {
    case mergeAny(count: Int)
    case mergeInChain(ChainID, count: Int)                  // was mergeSpecies(AnimalSpecies)
    case reachTier(ChainCategory, tier: Int, count: Int)    // was reachStage(RescueStage)
    case spawnBase(count: Int)                              // was rescueStrays
    /// D6 (Spec_SpendQuotaDailies.md) — spend N of a currency. Daily challenges
    /// only, for now: standing quests would need their own hand-derived
    /// per-difficulty counts and raise a reward-rebate question neither
    /// applies to dailies, which pay no per-slot reward at all (see that
    /// spec's §2 for why extending there was confirmed out of scope).
    case spendCurrency(RewardKind, count: Int)

    var targetCount: Int {
        switch self {
        case .mergeAny(let c), .mergeInChain(_, let c),
             .reachTier(_, _, let c), .spawnBase(let c),
             .spendCurrency(_, let c): return c
        }
    }
    var description: String {
        switch self {
        case .mergeAny(let c):
            return "Complete \(c) merge\(c == 1 ? "" : "s")"
        case .mergeInChain(let id, let c):
            let plural = c == 1 ? "" : "s"
            guard let chain = ContentRegistry.shared.chain(id) else {
                return "Merge \(c) animal\(plural)"
            }
            // Animal family names are already plural ("Canines"); supply chain
            // names ("Grooming", "Food") don't take a plural of their own.
            return chain.category == .animal
                ? "Merge \(c) \(chain.displayName)"
                : "Merge \(c) \(chain.displayName) item\(plural)"
        case .reachTier(_, let tier, let c):
            // Describe the progression step by its generic stage label plus tier number so it
            // stays readable even though board tile names are now family-specific.
            let stageLabel = QuestGoal.animalTierAppearance(tier: tier).label
            return "Get \(c) animal\(c == 1 ? "" : "s") to \(stageLabel) (Tier \(tier + 1))"
        case .spawnBase(let c):
            return "Rescue \(c) animal\(c == 1 ? "" : "s")"
        case .spendCurrency(let kind, let c):
            return "Spend \(c) \(kind == .kibble ? "Kibble" : "Dog Tags")"
        }
    }
    /// SF Symbol name for this goal type.
    var icon: String {
        switch self {
        case .mergeAny:                  return "shuffle"
        case .mergeInChain(let id, _):   return ContentRegistry.shared.chain(id)?.tiers.first?.symbol ?? "pawprint.fill"
        case .reachTier(_, let tier, _): return QuestGoal.animalTierAppearance(tier: tier).symbol
        case .spawnBase:                 return "house.fill"
        case .spendCurrency(let kind, _): return kind == .kibble ? "pawprint" : "tag.fill"
        }
    }
    var iconColor: Color {
        switch self {
        case .mergeAny:                  return .blue
        case .mergeInChain(let id, _):   return ContentRegistry.shared.chain(id)?.tiers.first?.tint ?? .brown
        case .reachTier(_, let tier, _): return QuestGoal.animalTierAppearance(tier: tier).color
        case .spawnBase:                 return .green
        case .spendCurrency(let kind, _): return kind == .kibble ? .green : .blue
        }
    }

    // Deduplication key — two goals with the same key are considered equivalent
    // for the purpose of keeping standing quests varied.
    var dedupeKey: String {
        switch self {
        case .mergeAny:                  return "mergeAny"
        case .mergeInChain(let id, _):   return "mergeInChain:\(id)"
        case .reachTier(_, let tier, _): return "reachTier:\(tier)"
        case .spawnBase:                 return "spawnBase"
        case .spendCurrency(let kind, _): return "spendCurrency:\(kind.rawValue)"
        }
    }

    // MARK: Animal tier appearance — covers all 12 tiers (0–11).
    // Tiers 0–8 preserve the original RescueStage colors/symbols; tiers 9–11 use
    // higher-prestige gold tones for the top era.
    //
    // Phase 2b: the era that survived the 15→12 cut is the old top era (indices
    // 12–14), so its appearance moved down with it. Elite/Champion/Legendary went
    // with the dropped era.
    static func animalTierAppearance(tier: Int) -> (label: String, symbol: String, color: Color) {
        switch tier {
        case 0:  return ("Rescued",       "heart.fill",            .orange)
        case 1:  return ("Groomed",       "scissors",              .blue)
        case 2:  return ("Vaccinated",    "cross.circle.fill",     Color(red: 0.10, green: 0.70, blue: 0.70))
        case 3:  return ("Trained",       "star.circle.fill",      Color(red: 0.60, green: 0.30, blue: 0.85))
        case 4:  return ("Foster",        "house.fill",            Color(red: 0.80, green: 0.55, blue: 0.10))
        case 5:  return ("Adopted",       "checkmark.circle.fill", .green)
        case 6:  return ("Bonded",        "person.2.fill",         Color(red: 0.90, green: 0.35, blue: 0.60))
        case 7:  return ("Community Fav", "crown.fill",            Color(red: 0.95, green: 0.50, blue: 0.10))
        case 8:  return ("Ambassador",    "medal.fill",            Color(red: 0.95, green: 0.80, blue: 0.10))
        case 9:  return ("Mythic",        "trophy.fill",           Color(red: 0.85, green: 0.68, blue: 0.10))
        case 10: return ("Ancient",       "crown.circle.fill",     Color(red: 0.90, green: 0.75, blue: 0.08))
        default: return ("Primordial",    "flame.fill",            Color(red: 0.95, green: 0.82, blue: 0.05))
        }
    }

    // Convenience wrappers — kept for backwards-compatible call sites; delegate to animalTierAppearance.
    static func animalTierLabel(_ tier: Int) -> String  { animalTierAppearance(tier: tier).label }
    static func animalTierSymbol(_ tier: Int) -> String { animalTierAppearance(tier: tier).symbol }
    static func animalTierColor(_ tier: Int) -> Color   { animalTierAppearance(tier: tier).color }
}

struct Quest: Identifiable, Codable {
    var id = UUID()
    var goal: QuestGoal
    var difficulty: QuestDifficulty
    var progress: Int = 0
    var dogTagReward: Int
    var kibbleReward: Int
    var isComplete: Bool         { progress >= goal.targetCount }
    var progressFraction: Double { min(Double(progress) / Double(goal.targetCount), 1.0) }
    var progressText: String     { "\(min(progress, goal.targetCount))/\(goal.targetCount)" }
}

/// One creature a daily task asks for — a specific chain at a specific merge
/// stage, and how many copies of it.
///
/// Deliberately **not** `OrderLine`. That type carries `fulfilled`, a
/// credit-on-merge counter incremented when the player *makes* the item;
/// daily tasks are credit-on-possession, satisfied by what is standing on the
/// board right now (see `Spec_DailyHandInTasks.md` §2/§3). Carrying a field
/// whose semantics are the opposite of this system's is how two systems drift
/// into each other.
struct DailyTaskLine: Codable, Equatable, Hashable {
    var chainID: ChainID
    var tier: Int
    /// Copies of this creature the task wants.
    var count: Int

    var key: ChainTierKey { ChainTierKey(chainID: chainID, tier: tier) }

    // Registry-backed display helpers, same pattern as `OrderLine`.
    var symbol: String   { ContentRegistry.shared.tier(chainID, tier)?.symbol ?? "pawprint.fill" }
    var tint: Color      { ContentRegistry.shared.tier(chainID, tier)?.tint ?? .brown }
    var color: Color     { ContentRegistry.shared.tier(chainID, tier)?.color ?? .gray }
    var tierName: String { ContentRegistry.shared.tier(chainID, tier)?.name ?? "animal" }
    var stageLabel: String { QuestGoal.animalTierLabel(tier) }

    /// The real illustrated art for this creature at this exact stage — the
    /// whole point of the redesign. `nil` only for a chain with no delivered
    /// art, in which case the card falls back to `symbol`.
    var artImage: Image? { ContentRegistry.shared.chain(chainID)?.artImage(forTier: tier) }
}

/// One of the three daily hand-in tasks (`Spec_DailyHandInTasks.md`).
///
/// Holds no `progress`: fulfilment is derived from a live board census every
/// render (`MergeBoardViewModel.boardTaskCensus`), never accumulated. That is
/// what keeps the card and the board highlight correct when pieces are merged
/// away, sold, stashed in inventory, or eaten by another task's claim — a
/// stored counter drifts on every one of those.
struct DailyChallenge: Identifiable, Codable {
    var id = UUID()
    var lines: [DailyTaskLine]
    var difficulty: QuestDifficulty
    /// Coins paid when the player presses Claim and surrenders the pieces.
    /// Rolled once at generation so the card can show a stable number.
    var coinReward: Int
    var isClaimed: Bool = false

    /// Total creatures asked for, across every line.
    var wantedCount: Int { lines.reduce(0) { $0 + $1.count } }

    /// An empty basket is never stocked — it would otherwise read as instantly
    /// claimable if one ever slipped through generation or migration.
    func isStocked(census: [ChainTierKey: Int]) -> Bool {
        !lines.isEmpty && lines.allSatisfy { (census[$0.key] ?? 0) >= $0.count }
    }

    func held(_ line: DailyTaskLine, census: [ChainTierKey: Int]) -> Int {
        min(census[line.key] ?? 0, line.count)
    }

    func heldTotal(census: [ChainTierKey: Int]) -> Int {
        lines.reduce(0) { $0 + held($1, census: census) }
    }

    func progressFraction(census: [ChainTierKey: Int]) -> Double {
        let wanted = wantedCount
        guard wanted > 0 else { return 0 }
        return min(Double(heldTotal(census: census)) / Double(wanted), 1.0)
    }
}

// ============================================================
// MARK: - ADOPTION ORDER BOARD
// ============================================================

/// A named family or individual who wants to adopt a specific animal.
struct AdoptionFamily {
    let name: String
    let sfSymbol: String
    let color: Color
}

/// The fixed roster of adopting families shown on the order board.
let adoptionFamilies: [AdoptionFamily] = [
    AdoptionFamily(name: "The Chen Family",   sfSymbol: "figure.2.and.child.holdinghands", color: Color(red: 0.25, green: 0.55, blue: 0.85)),
    AdoptionFamily(name: "Dr. Sarah Park",    sfSymbol: "stethoscope",                     color: Color(red: 0.20, green: 0.65, blue: 0.60)),
    AdoptionFamily(name: "Jake & Emma",       sfSymbol: "person.2.fill",                   color: Color(red: 0.90, green: 0.50, blue: 0.15)),
    AdoptionFamily(name: "Grandma Rose",      sfSymbol: "figure.wave",                     color: Color(red: 0.60, green: 0.30, blue: 0.70)),
    AdoptionFamily(name: "The Rivera Kids",   sfSymbol: "figure.play",                     color: Color(red: 0.25, green: 0.65, blue: 0.35)),
    AdoptionFamily(name: "Officer Martinez",  sfSymbol: "shield.fill",                     color: Color(red: 0.20, green: 0.40, blue: 0.75)),
    AdoptionFamily(name: "Coach Thompson",    sfSymbol: "figure.run",                      color: Color(red: 0.85, green: 0.30, blue: 0.25)),
    AdoptionFamily(name: "Artist Luna",       sfSymbol: "paintbrush.pointed.fill",         color: Color(red: 0.85, green: 0.35, blue: 0.65)),
    AdoptionFamily(name: "The Murphy Family", sfSymbol: "house.fill",                      color: Color(red: 0.55, green: 0.40, blue: 0.25)),
    AdoptionFamily(name: "Professor Hayes",   sfSymbol: "book.fill",                       color: Color(red: 0.35, green: 0.40, blue: 0.75)),
    AdoptionFamily(name: "Twins Mia & Leo",   sfSymbol: "person.2.wave.2.fill",            color: Color(red: 0.20, green: 0.70, blue: 0.80)),
    AdoptionFamily(name: "The Singh Seniors", sfSymbol: "figure.walk.motion",              color: Color(red: 0.65, green: 0.45, blue: 0.20)),
]

/// Items still owed on a basket when its family says "Almost there!".
let orderAlmostThereRemaining = 1

/// Duration (seconds) an active urgent order stays open before it's missed
/// (Phase 5, Task 5.2). The 4 persistent order slots have no timer at all — this
/// is now the only order-side countdown in the game.
let urgentOrderDuration: Double = 900
/// How long the urgent-order slot sits empty after a miss before a new one
/// spawns. This is the "real stakes" the persistent slots never had: nothing is
/// silently replaced, the player waits.
let urgentOrderRespawnCooldown: Double = 1800
/// Reward bonus on top of a normal order's payout — the urgent order should feel
/// worth rushing for, not just risky.
let urgentOrderRewardMultiplier: Double = 1.5

/// The kind of payload a single `OrderReward` carries.
enum RewardKind: String, Codable, CaseIterable {
    case dogTags
    case coins
    case kibble
    case xp
    case cardPack
    case boardItem     // recirculation — Phase 2
    case material      // wood / metal / cement — Phase 2
    case eventToken    // Phase 6
}

/// A single reward payload attached to an order.
/// `payloadID` / `payloadTier` carry kind-specific detail:
///   .cardPack   → payloadID = CardPackType.rawValue
///   .boardItem  → payloadID = ChainID, payloadTier = tier index
///   .material   → payloadID = material chain ID, payloadTier = tier index
///   .eventToken → payloadID = event token identifier
struct OrderReward: Codable, Equatable {
    var kind: RewardKind
    var amount: Int
    var payloadID: String? = nil
    var payloadTier: Int? = nil
}

extension Array where Element == OrderSlot {
    /// The slot the on-hold tip's hand rests on: the first one the board is holding.
    var firstHeldIndex: Int? { firstIndex { $0.state == .held } }
}

/// A specific adoption request from a named family for a particular animal type.
///
/// Carries no timer of its own (Phase 5, Task 5.2) — the 4 board slots this
/// backs are persistent, sitting until fulfilled. The one place a countdown
/// still applies is the separate urgent order (`AdoptionBoard.urgentOrder`),
/// which reuses this same struct for its descriptive/reward data and tracks
/// `urgentOrderTimeRemaining` alongside it rather than on the struct itself.
/// One requested item within an order's basket — a specific chain at a specific
/// tier, and how many copies of it the order wants.
///
/// Schema v37 (Phase: order baskets). Before v37 an `AdoptionOrder` carried a
/// single flattened `wantedChainID`/`wantedTier`/`wantedCount`/`fulfilled`
/// quartet, so an order could only ever ask for N copies of one item. Lines
/// exist so one order can ask for several *different* items, each at its own
/// tier and potentially from a different chain — matching the reference titles,
/// where a card might want a mid-chain item from two unrelated chains at once.
///
/// Deliberately not `Identifiable`: a line has no identity beyond its position
/// in the basket, and adding a persisted UUID per line would grow every save
/// for nothing. Views iterate `lines.indices`.
struct OrderLine: Codable, Equatable, Hashable {
    var chainID: ChainID
    var tier: Int
    /// Copies of this item wanted. 1 or 2 today.
    var count: Int
    var fulfilled: Int = 0

    var isComplete: Bool { fulfilled >= count }

    // Registry-backed display helpers, same pattern as the order's own.
    var symbol: String { ContentRegistry.shared.tier(chainID, tier)?.symbol ?? "pawprint.fill" }
    var tint: Color    { ContentRegistry.shared.tier(chainID, tier)?.tint ?? .brown }
    var color: Color   { ContentRegistry.shared.tier(chainID, tier)?.color ?? .gray }
    var tierName: String { ContentRegistry.shared.tier(chainID, tier)?.name ?? "animal" }

    /// e.g. "a Pup" or "2 Tabbies".
    var lineDescription: String {
        let prefix = count == 1 ? "a" : "\(count)"
        let plural = count > 1 ? "s" : ""
        return "\(prefix) \(tierName)\(plural)"
    }
}

/// A chain/tier pair, for set membership and counting.
struct ChainTierKey: Hashable {
    let chainID: ChainID
    let tier: Int
}

/// What the board holds against an order card (D14): one flag per basket line,
/// how many copies of each line's item the board holds for it, and whether the
/// whole card is ready to deliver. Derived, never persisted.
struct OrderHeldState: Equatable {
    let heldLines: [Bool]
    /// Copies held for each line, `0...line.count`. Lines naming the same item
    /// draw on the census in order, so the second line only gets what the first
    /// left over. Drives the per-copy slots (`AdoptionOrder.slots(census:)`).
    let heldCopies: [Int]
    let isReady: Bool
}

/// What one slot on an order card shows (`Spec_HeldItemOrders.md` §4). A card
/// shows one slot per wanted copy, so a line with `count` 2 is two slots.
enum OrderSlotState: Equatable {
    /// The board does not hold this copy.
    case missing
    /// The board holds this copy but the card is still short of something:
    /// the muted highlight.
    case held
    /// Every slot on the card is held: the vivid highlight, and Deliver shows.
    case ready
    /// The order was delivered; shown during the replacement pause ("Adopted!").
    case delivered
}

/// One slot on an order card: which line it belongs to, which copy of that
/// line it is, and its state.
struct OrderSlot: Equatable {
    let lineIndex: Int
    let copy: Int
    let state: OrderSlotState
}

/// A specific adoption request from a named family — a basket of one or more
/// `OrderLine`s, all of which must be filled before the order pays out.
struct AdoptionOrder: Identifiable, Codable {
    var id = UUID()
    /// Index into the fixed `adoptionFamilies` roster (persisted instead of the
    /// struct itself, which carries a non-Codable `Color`).
    var familyIndex: Int
    /// The basket. Never empty in practice; the accessors below degrade safely
    /// if it ever is rather than trapping on `lines[0]`.
    var lines: [OrderLine]
    var rewards: [OrderReward] = []
    var isClaimed: Bool = false

    /// Resolves the family from the fixed roster (clamped for safety).
    var family: AdoptionFamily {
        adoptionFamilies[max(0, min(familyIndex, adoptionFamilies.count - 1))]
    }

    // ── Pre-v37 single-item accessors ───────────────────────────────
    //
    // Read-only shims over the first line, kept so the many call sites that
    // predate baskets (economy tests, spotlight matching, the "is this item
    // wanted" checks) compile and behave unchanged for single-line orders —
    // the same compatibility approach `rewardDogTags` & co. took when Task 1.1
    // replaced the flat reward fields with `rewards: [OrderReward]`.
    //
    // Deliberately NOT settable: "the" fulfilled count is ambiguous once a basket
    // has several lines. Since D14 nothing advances it a line at a time at all:
    // an order is filled by items *held on the board* (`heldState(census:)`), and
    // `fulfilled` only jumps to `count` when the order is delivered
    // (`markDelivered()`), so `isComplete` keeps meaning "delivered".
    var wantedChainID: ChainID { lines.first?.chainID ?? ContentRegistry.animalChainID(.dog) }
    var wantedTier: Int        { lines.first?.tier ?? 0 }
    var wantedCount: Int       { lines.reduce(0) { $0 + $1.count } }
    var fulfilled: Int         { lines.reduce(0) { $0 + $1.fulfilled } }

    // Registry-backed display helpers (keep the views free of registry plumbing).
    var iconSymbol: String { lines.first?.symbol ?? "pawprint.fill" }
    var iconTint: Color    { lines.first?.tint ?? .brown }
    var stageColor: Color  { lines.first?.color ?? .gray }
    var stageBadgeSymbol: String { QuestGoal.animalTierSymbol(wantedTier) }

    /// Every line filled. An empty basket is *not* complete — it would otherwise
    /// read as instantly claimable if one ever slipped through.
    var isComplete: Bool { !lines.isEmpty && lines.allSatisfy(\.isComplete) }

    /// One item short of a basket of two or more — the moment the family speaks
    /// up ("Almost there!", `Spec_TravelTownReview_Draft.md` §5). A single-item
    /// order has no "almost": it is either unfilled or done. Claimed orders and
    /// complete ones never nudge.
    var isAlmostThere: Bool {
        guard !isClaimed, !isComplete, wantedCount >= 2 else { return false }
        return wantedCount - fulfilled == orderAlmostThereRemaining
    }

    var progressFraction: Double {
        let wanted = wantedCount
        guard wanted > 0 else { return 0 }
        return min(Double(fulfilled) / Double(wanted), 1.0)
    }

    // ── Held-item rule (D14, Spec_HeldItemOrders.md §1) ─────────────────
    //
    // An order is filled by what the board *holds*, read live from the census
    // (`MergeBoardViewModel.boardTaskCensus`), never accumulated. Nothing here is
    // persisted; `fulfilled` is only set when the order is delivered.

    /// Copies wanted per chain/tier, summed across lines (a basket may list the
    /// same item as two separate lines, which must consume two copies).
    var wantedCounts: [ChainTierKey: Int] {
        var counts: [ChainTierKey: Int] = [:]
        for line in lines {
            counts[ChainTierKey(chainID: line.chainID, tier: line.tier), default: 0] += line.count
        }
        return counts
    }

    /// Which lines the board holds enough copies for, and whether the whole card
    /// is ready. Lines naming the same item draw on the census in order, so two
    /// lines of one Pup need two Pups held, not one. A claimed (delivered) order
    /// holds nothing. Matching is by chain and tier only; a wildcard is never in
    /// the census as another chain's item (Q18 a).
    func heldState(census: [ChainTierKey: Int]) -> OrderHeldState {
        guard !isClaimed, !lines.isEmpty else {
            return OrderHeldState(heldLines: lines.map { _ in false },
                                  heldCopies: lines.map { _ in 0 }, isReady: false)
        }
        var drawn: [ChainTierKey: Int] = [:]
        let copies: [Int] = lines.map { line in
            let key = ChainTierKey(chainID: line.chainID, tier: line.tier)
            let available = max(0, (census[key] ?? 0) - drawn[key, default: 0])
            drawn[key, default: 0] += line.count
            return min(line.count, available)
        }
        let held = zip(lines, copies).map { $0.1 >= $0.0.count }
        return OrderHeldState(heldLines: held, heldCopies: copies, isReady: held.allSatisfy { $0 })
    }

    /// One slot per wanted copy, in line order (`Spec_HeldItemOrders.md` §4).
    /// `canDeliver` is false for an urgent order whose clock has run out: its
    /// items may all be held, but it can no longer be delivered, so it never
    /// reads as ready.
    func slots(census: [ChainTierKey: Int], canDeliver: Bool = true) -> [OrderSlot] {
        let held = heldState(census: census)
        let ready = held.isReady && canDeliver
        var result: [OrderSlot] = []
        for (i, line) in lines.enumerated() {
            let heldCount = held.heldCopies.indices.contains(i) ? held.heldCopies[i] : 0
            for copy in 0..<max(0, line.count) {
                let state: OrderSlotState
                if isClaimed { state = .delivered }
                else if ready { state = .ready }
                else if copy < heldCount { state = .held }
                else { state = .missing }
                result.append(OrderSlot(lineIndex: i, copy: copy, state: state))
            }
        }
        return result
    }

    /// Ready to deliver: every line held. A part-held card is not ready and
    /// delivers nothing (no partial delivery).
    func isReady(census: [ChainTierKey: Int]) -> Bool {
        heldState(census: census).isReady
    }

    /// Items still missing from the board, summed across the basket.
    func missingCount(census: [ChainTierKey: Int]) -> Int {
        wantedCounts.reduce(0) { $0 + max(0, $1.value - (census[$1.key] ?? 0)) }
    }

    /// One item short of a basket of two or more, judged against the board
    /// (`Spec_TravelTownReview_Draft.md` §5). The stored `isAlmostThere` can no
    /// longer fire under D14 because `fulfilled` stays 0 until delivery.
    func isAlmostThere(census: [ChainTierKey: Int]) -> Bool {
        guard !isClaimed, wantedCount >= 2 else { return false }
        return missingCount(census: census) == orderAlmostThereRemaining
    }

    /// Records delivery: every line reads as filled and the order as claimed, so
    /// `isComplete` and the "Adopted!" state keep meaning "delivered".
    mutating func markDelivered() {
        for i in lines.indices { lines[i].fulfilled = lines[i].count }
        isClaimed = true
    }

    /// Whether `chainID`/`tier` satisfies any still-unfilled line.
    func wants(chainID: ChainID, tier: Int) -> Bool {
        lines.contains { $0.chainID == chainID && $0.tier == tier && !$0.isComplete }
    }

    /// Smile points this order banks when claimed (§2), from its deepest line.
    ///
    /// Computed rather than stored: it is a pure function of `lines`, which are
    /// already persisted, so storing it would add a schema field that can only
    /// ever drift from the order it describes. The spec's first draft proposed
    /// a stored `smileValue`; deriving it is strictly better and needs no
    /// migration.
    var smileValue: Int { smilePoints(forTier: lines.map(\.tier).max() ?? 0) }

    /// Human-readable request shown on the card — "a Tabby", or "a Pup + 2 Kits"
    /// once a basket carries more than one line.
    var orderDescription: String {
        lines.map(\.lineDescription).joined(separator: " + ")
    }
}

extension AdoptionOrder {
    /// Single-line convenience init preserving the pre-v37 call shape.
    /// Used by tests and by any caller that only ever wanted one item type.
    init(id: UUID = UUID(),
         familyIndex: Int,
         wantedChainID: ChainID,
         wantedTier: Int,
         wantedCount: Int,
         fulfilled: Int = 0,
         rewards: [OrderReward] = [],
         isClaimed: Bool = false) {
        self.init(id: id,
                  familyIndex: familyIndex,
                  lines: [OrderLine(chainID: wantedChainID, tier: wantedTier,
                                    count: wantedCount, fulfilled: fulfilled)],
                  rewards: rewards,
                  isClaimed: isClaimed)
    }
}

/// Computed accessors preserving the pre-Task-1.1 field names so PanelViews and
/// other UI reading `order.rewardDogTags` / `.rewardCoins` / `.rewardCardPack`
/// compile untouched against the new `rewards: [OrderReward]` list.
extension AdoptionOrder {
    var rewardDogTags: Int { rewards.first { $0.kind == .dogTags }?.amount ?? 0 }
    var rewardCoins: Int   { rewards.first { $0.kind == .coins   }?.amount ?? 0 }
    var rewardCardPack: CardPackType? {
        guard let raw = rewards.first(where: { $0.kind == .cardPack })?.payloadID else { return nil }
        return CardPackType(rawValue: raw)
    }
    /// The hard slot's material reward (Task 5.3), if this order carries one.
    var materialReward: OrderReward? { rewards.first { $0.kind == .material } }
}

// ============================================================
// MARK: - IAP MODELS
// ============================================================

enum IAPProduct: String, CaseIterable {
    case kibbleSmall   = "com.pawsanctuary.kibble.small"
    case kibbleMedium  = "com.pawsanctuary.kibble.medium"
    case kibbleLarge   = "com.pawsanctuary.kibble.large"
    case dogTagsSmall  = "com.pawsanctuary.dogtags.small"
    case dogTagsMedium = "com.pawsanctuary.dogtags.medium"
    case dogTagsLarge  = "com.pawsanctuary.dogtags.large"
    case starterBundle = "com.pawsanctuary.bundle.starter"
    case sanctuaryPass = "com.pawsanctuary.pass.monthly"
    /// Unlocks the paid lane of whichever event is currently active (Phase 6b,
    /// Pass). Deliberately not named/branded like `sanctuaryPass` — that's a
    /// permanent, recurring subscription; this is a per-event, one-time
    /// consumable unlock. See specs/Spec_Phase6b_Pass.md §0/§3.3.
    case eventPass = "com.pawsanctuary.eventpass"
    /// Repeatable — one purchase advances the Reward Ladder by exactly one
    /// rung (Phase 6b, Reward Ladder, D8). Reward comes from
    /// ProgressTrackRegistry at purchase time via the current rung, same
    /// reasoning as eventPass above — no static kibbleAmount/dogTagAmount.
    /// See specs/Spec_Phase6b_RewardLadder.md §3.1.
    case rewardLadderRung = "com.pawsanctuary.rewardladder.rung"
    /// One-time, per-Drive unlock (`specs/Spec_KibbleDrive_Draft.md` §5). Like
    /// `eventPass` and unlike `rewardLadderRung`, it is bought **once per
    /// event** and grants nothing directly — it makes already-earned rungs
    /// claimable. So no static `kibbleAmount`/`dogTagAmount`: what the player
    /// ends up with depends entirely on how far they push the ladder.
    case kibbleDrive = "com.pawsanctuary.kibbledrive"
    // Energy Packs — bundle of kibble + dog tags + spawner + card pack
    case energySmall  = "com.pawsanctuary.energy.small"    // ~$0.99
    case energyMedium = "com.pawsanctuary.energy.medium"   // ~$2.99
    case energyLarge  = "com.pawsanctuary.energy.large"    // ~$4.99
    case energyXL     = "com.pawsanctuary.energy.xl"       // ~$9.99

    var displayName: String {
        switch self {
        case .kibbleSmall:   return "Small Kibble Bag"
        case .kibbleMedium:  return "Medium Kibble Bag"
        case .kibbleLarge:   return "Large Kibble Bag"
        case .dogTagsSmall:  return "Dog Tag Pack"
        case .dogTagsMedium: return "Dog Tag Bundle"
        case .dogTagsLarge:  return "Dog Tag Jackpot"
        case .starterBundle: return "Sanctuary Starter Pack"
        case .sanctuaryPass: return "Sanctuary Pass (Monthly)"
        case .eventPass:     return "Event Pass"
        case .rewardLadderRung: return "Reward Ladder"
        case .kibbleDrive:      return "Kibble Drive"
        case .energySmall:   return "Small Energy Pack"
        case .energyMedium:  return "Medium Energy Pack"
        case .energyLarge:   return "Large Energy Pack"
        case .energyXL:      return "XL Energy Pack"
        }
    }
    var icon: String {
        switch self {
        case .kibbleSmall, .kibbleMedium, .kibbleLarge:    return "pawprint"
        case .dogTagsSmall, .dogTagsMedium, .dogTagsLarge: return "tag.fill"
        case .starterBundle:                               return "gift.fill"
        case .sanctuaryPass:                               return "medal.fill"
        case .eventPass:                                   return "star.circle.fill"
        case .rewardLadderRung:                            return "arrow.up.right.square.fill"
        case .kibbleDrive:                                 return "shippingbox.fill"
        case .energySmall, .energyMedium,
             .energyLarge, .energyXL:                     return "bolt.circle.fill"
        }
    }
    var kibbleAmount: Int? {
        switch self {
        case .kibbleSmall:   return 60
        case .kibbleMedium:  return 180
        case .kibbleLarge:   return 600
        case .starterBundle: return 100
        default:             return nil
        }
    }
    var dogTagAmount: Int? {
        switch self {
        case .dogTagsSmall:  return 15
        case .dogTagsMedium: return 60
        case .dogTagsLarge:  return 175
        case .starterBundle: return 20
        default:             return nil
        }
    }
    var isSubscription: Bool { self == .sanctuaryPass }

    /// Contents for energy pack IAPs; nil for non-energy-pack products.
    var energyPackContents: EnergyPackContents? {
        switch self {
        case .energySmall:
            return EnergyPackContents(crates: energyPackCrates(.energySmall), dogTags: 8,
                                      spawnerLevel: .rescueCrate, spawnerCount: 1,
                                      cardPack: .star2, previewPrice: "$0.99")
        case .energyMedium:
            return EnergyPackContents(crates: energyPackCrates(.energyMedium), dogTags: 20,
                                      spawnerLevel: .shelterPod, spawnerCount: 1,
                                      cardPack: .star4, previewPrice: "$2.99")
        case .energyLarge:
            return EnergyPackContents(crates: energyPackCrates(.energyLarge), dogTags: 40,
                                      spawnerLevel: .fosterHome, spawnerCount: 1,
                                      cardPack: .star5, previewPrice: "$4.99")
        case .energyXL:
            return EnergyPackContents(crates: energyPackCrates(.energyXL), dogTags: 80,
                                      spawnerLevel: .fosterHome, spawnerCount: 2,
                                      cardPack: .star6, previewPrice: "$9.99")
        default:
            return nil
        }
    }
}

// ============================================================
// MARK: - COMMERCE STATE (Phase 1, Task 1.4)
// ============================================================

/// Behavioural history for offer targeting, difficulty scaling, and the Phase 3
/// first-purchase gate. Recorded starting Phase 1; cannot be backfilled for
/// players who installed before this shipped.
struct PlayerCommerceState: Codable, Equatable {
    var firstLaunchDate: Date? = nil
    var purchaseCount: Int = 0
    /// Total spend in integer micros (USD × 1,000,000) — avoids Double drift.
    var totalSpendMicros: Int = 0
    var lastPurchaseDate: Date? = nil

    /// Times the player has hit zero kibble while trying to act.
    var wallEventsTotal: Int = 0
    var lastWallDate: Date? = nil
    /// What they were blocked on at the most recent wall event.
    var lastWallChainID: String? = nil
    var lastWallTier: Int? = nil

    /// Flips permanently once the player first reaches a genuine wall.
    /// Phase 3 uses this (with player level) to gate monetization surfaces.
    var hasReachedFirstWall: Bool = false

    var hasEverPurchased: Bool { purchaseCount > 0 }
    var averagePurchaseMicros: Int { purchaseCount == 0 ? 0 : totalSpendMicros / purchaseCount }
    var daysSinceLastPurchase: Int? {
        guard let last = lastPurchaseDate else { return nil }
        return Calendar.current.dateComponents([.day], from: last, to: Date()).day
    }
}

// ============================================================
// MARK: - VIP LADDER (Gap_Analysis_Round2 3.7)
// ============================================================
//
// Purchase-progress promotion: lifetime real-money spend climbs a permanent,
// never-expiring ladder — a standard VIP-club convention, chosen deliberately
// over a time-limited grand-prize event (the more aggressive option the
// source doc also offered). Every level stacks the same +1 kibble/regen
// perk used by the Sanctuary Map's own upgrades (`UpgradeBonus.merging`), so
// VIP status and map progression compound through one shared system rather
// than two. One-time rewards scale linearly with level — generous, but never
// close to refunding what was actually spent.

struct VIPTier: Identifiable {
    var id: Int { level }
    let level: Int
    /// Cumulative lifetime spend required, in micros (USD × 1,000,000) — same
    /// unit as `PlayerCommerceState.totalSpendMicros`.
    let thresholdMicros: Int
    let bonus: UpgradeBonus
    let kibbleReward: Int
    let dogTagReward: Int
    let coinReward: Int
}

let vipTiers: [VIPTier] = [
    VIPTier(level: 1,  thresholdMicros: 5_000_000,     bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 50,   dogTagReward: 5,   coinReward: 100),
    VIPTier(level: 2,  thresholdMicros: 15_000_000,    bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 100,  dogTagReward: 10,  coinReward: 200),
    VIPTier(level: 3,  thresholdMicros: 35_000_000,    bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 150,  dogTagReward: 15,  coinReward: 300),
    VIPTier(level: 4,  thresholdMicros: 75_000_000,    bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 200,  dogTagReward: 20,  coinReward: 400),
    VIPTier(level: 5,  thresholdMicros: 150_000_000,   bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 300,  dogTagReward: 30,  coinReward: 600),
    VIPTier(level: 6,  thresholdMicros: 300_000_000,   bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 400,  dogTagReward: 40,  coinReward: 800),
    VIPTier(level: 7,  thresholdMicros: 500_000_000,   bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 500,  dogTagReward: 50,  coinReward: 1000),
    VIPTier(level: 8,  thresholdMicros: 800_000_000,   bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 600,  dogTagReward: 60,  coinReward: 1200),
    VIPTier(level: 9,  thresholdMicros: 1_200_000_000, bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 800,  dogTagReward: 80,  coinReward: 1500),
    VIPTier(level: 10, thresholdMicros: 2_000_000_000, bonus: UpgradeBonus(kibblePerRegen: 1), kibbleReward: 1000, dogTagReward: 100, coinReward: 2000),
]

extension PlayerCommerceState {
    /// The highest tier whose threshold lifetime spend has met. 0 = no tier reached.
    var vipLevel: Int { vipTiers.last(where: { totalSpendMicros >= $0.thresholdMicros })?.level ?? 0 }
}

// ============================================================
// MARK: - CONSTANTS
// ============================================================

// ── Weekly / monthly goal constants ──────────────────────────
//
// Rescaled in Phase 2c. These are thresholds on coins *earned this week*, and
// the coin faucet moved by roughly 45× — the old Bronze 50 would have been
// cleared by a single mid-tier order, silently, because these live here and the
// payout formula lives in AdoptionBoard.
//
// Anchored on mid-game income: a level-30 player fulfilling orders earns roughly
// 3,000 coins/day, so Gold at 12,000 asks for about four days of engagement and
// Bronze lands on day one. The original 1 : 2.4 : 5 spacing is preserved.
let weeklyGoalBronzeCoins  = 2_500
let weeklyGoalSilverCoins  = 6_000
let weeklyGoalGoldCoins    = 12_000
/// Default number of Gold weeks required to complete the monthly goal.
/// Foster Haven T2 can reduce this by 1.
let monthlyGoalWeeksNeeded = 3

// ── Smile Points (specs/Spec_OrdersAndTasks_Draft.md §2) ──────
//
// A second, coarser reward loop on top of orders: every order carries a visible
// Smile value, completing it banks that value, and filling the bar scatters a
// bundle of board items across the board. Distinct from Care Points (§4) on
// purpose — Care Points is a weekly ladder over *all* task surfaces paying
// currency, this is a fast repeating cycle over *orders alone* paying board
// material. One measures the week, the other keeps the order loop rewarding.

/// Smile value of an order, from the deepest tier it asks for.
///
/// Visible on the order card before the player commits to chasing it, which is
/// the property that makes the mechanic work — the reference shows the value on
/// the card, not hidden behind a roll on some fraction of orders.
func smilePoints(forTier tier: Int) -> Int {
    switch tier {
    case ..<4:  return 1
    case 4...7: return 2
    default:    return 3
    }
}

/// Smile points needed to fill the bar.
///
/// **Not the reference's 12.** That number is sized for that game's order
/// cadence; PawSanctuary's economy model assumes a far busier board (~48 order
/// completions a day for an engaged player, `EconomySimulation.ordersPerDay`).
/// At an average Smile value of ~1.4, a 12-point bar fills roughly five times a
/// day, and a bundle that often is not a second reward loop — it is a firehose
/// of board material that erases the Phase 3 wall outright. Measured: at 12,
/// L45–L60 fell from 1.14/1.30 to 0.78/0.93, i.e. the game never walls.
///
/// 60 lands at about one bundle a day. `SmilePointsTests` asserts that cadence,
/// and `EconomyTests`' ratio curve is what caught the first two attempts.
let smilePointsGoal = 60

/// Tier offsets below `deepestUnlockedTier` for the items in one bundle.
///
/// Three items at descending tiers rather than three of the same — "a random
/// assortment at various merge states" is the point.
let smileBundleTierOffsets = [2, 3, 4]

/// Ceiling on a Smile-bundle item's tier — deliberately lower than
/// `recirculationMaxItemTier` (6), which the chests and power-up grants use.
///
/// Without a separate, lower cap the offsets above are meaningless past
/// mid-game: at `deepestUnlockedTier` 10 every one of [2, 3, 4] clamps to tier
/// 6, so the "assortment" collapses into three identical top-cap items worth
/// 64 kibble each. That is exactly how the first draft of this feature wiped
/// out the wall. Capping at 4 keeps the spread meaningful *and* keeps this
/// faucet a garnish on the order loop rather than a rival to the chests.
let smileBundleMaxItemTier = 4

// ── Care Points (specs/Spec_OrdersAndTasks_Draft.md §4) ───────
//
// The reference titles run a single points bar that *every* completed task
// pays into — orders, logins, merges, spend — with tiered milestone rewards
// over it. PawSanctuary already had every part of that except the conversion:
// the weekly goal is a tiered bar, but it is driven by `coinsEarnedThisWeek`,
// a currency accumulator, so finishing a quest or a daily challenge advanced
// nothing above itself. Care Points are that missing conversion — one pool
// fed by task *completion*, so the separate task surfaces read as one campaign.
//
// Deliberately kept to its own bar rather than re-pointing the weekly goal,
// so the coin economy the weekly chest is tuned against is untouched.

/// Points awarded for claiming a completed quest, by difficulty.
///
/// Large next to `carePointsPerOrder` on purpose. A quest spans many merges —
/// the same reasoning `QuestDifficulty.coinReward` records — and orders are so
/// much more frequent that weighting them comparably would make this bar an
/// order counter with a quest rounding error on top. `CarePointsTests`
/// asserts orders alone cannot clear Gold, which is what holds this in place.
func carePoints(forQuest difficulty: QuestDifficulty) -> Int {
    switch difficulty {
    case .easy:      return 8
    case .medium:    return 15
    case .hard:      return 30
    case .legendary: return 60
    }
}

/// Points for sweeping all three of a day's challenges.
let carePointsPerDailySweep = 25

/// Points for claiming a fulfilled adoption order.
///
/// Flat rather than tier-scaled: orders are by far the most frequent thing a
/// player completes (the economy model assumes ~40/day for an engaged player),
/// so scaling this with tier would make the bar almost entirely an order
/// counter and drown out the quest and daily-challenge contributions this
/// mechanic exists to surface.
let carePointsPerOrder = 1

// MARK: - iCloud Key-Value Storage

/// Whether the iCloud Key-Value Storage capability is provisioned for this build.
///
/// **Flip to `true` only after adding the capability in Xcode** (Signing &
/// Capabilities → + Capability → iCloud → Key-value storage), which is blocked on
/// paid Apple Developer enrollment (`TODO.md`). `GameStore` used to guard its
/// `NSUbiquitousKeyValueStore` calls with `FileManager.ubiquityIdentityToken`
/// alone, but that only says the *user* is signed into iCloud, not that *this
/// app* holds the entitlement. A signed-in device without the entitlement
/// therefore logged "Unable to find entitlement for KVS store" and "BUG IN
/// CLIENT OF KVS" on every load and save. Sync never worked in that state, so
/// gating it off changes no behaviour; saves stay local.
let iCloudKVSProvisioned = false

// MARK: - Kibble Drive (specs/Spec_KibbleDrive_Draft.md)

/// Drive Points an engaged player banks per day at the projection level,
/// from `EconomySimulation`'s own constants rather than estimated — §3.2:
/// 48.0 from orders + 21.4 from the daily sweep + 35.3 from quests. The spec's
/// own first draft guessed 74 by scaling Care Points Gold and was wrong; if
/// `carePointsPerOrder`, `orderCyclesPerDay` or the quest values are ever
/// retuned, this must be re-derived rather than nudged.
let kibbleDrivePointsPerDay = 105

/// Ceiling on the late-purchase catch-up grant (§7 open question 5, decided
/// 12 Sep 2026 — grant rather than a hard sales stop), as a fraction of the
/// points the buyer has **already banked themselves**.
///
/// Keying the cap to the player's own points rather than to the shortfall is
/// what keeps the grant from re-opening §3.5's ratio. A flat top-up to par
/// would hand an inactive day-3 buyer the whole 300-point ladder — 540 kibble
/// for $4.99 and no play at all — because granted points cost the buyer no
/// kibble while paying 1.80 each. Self-limiting instead:
///
/// - banked 0 (never played) → grant 0. Nothing was lost, so nothing is owed.
/// - banked at or above par → grant 0. No shortfall to close.
/// - banked mid-window → topped up, by at most half again of their own work.
///
/// Worst case a buyer converts P points into 1.5P. Against §3.5's measured
/// 7.1 kibble spent per point earned and 1.80 paid back, that moves the margin
/// of safety from ~3.9× to ~2.6× — thinner, still comfortably not a net kibble
/// source. `KibbleDrivePurchaseTests` asserts that bound so a later retune of
/// this constant fails loudly instead of quietly opening the faucet.
let kibbleDriveCatchUpCap = 0.5

/// Weekly milestone tiers over the Care Points pool. Rewards are deliberately
/// Dog Tags / XP / card packs only — **no kibble and no coins**.
///
/// That is a constraint, not an oversight. `EconomySimulation.dailySupply`
/// models the kibble faucet as a fixed `miscKibblePerDay = 75` covering
/// "login bonus, Loyalty Club, quests, daily challenges, weekly goals", and
/// the coin faucet is tuned against the Sanctuary Map's total cost. Paying
/// either currency here would understate supply in a model this project keeps
/// deliberately in step with the code. If kibble or coins are ever wanted in
/// this chest, `miscKibblePerDay` (or the coin model) must be re-derived first.
enum CarePointTier: Int, CaseIterable, Codable {
    case bronze = 0, silver, gold

    var pointsNeeded: Int {
        switch self {
        case .bronze: return carePointsBronze
        case .silver: return carePointsSilver
        case .gold:   return carePointsGold
        }
    }
    var displayName: String {
        switch self { case .bronze: return "Bronze"; case .silver: return "Silver"; case .gold: return "Gold" }
    }
    var color: Color {
        switch self {
        case .bronze: return Color(red: 0.72, green: 0.45, blue: 0.18)
        case .silver: return Color(red: 0.58, green: 0.60, blue: 0.65)
        case .gold:   return Color(red: 0.85, green: 0.68, blue: 0.10)
        }
    }
    var sfSymbol: String {
        switch self { case .bronze: return "pawprint.circle.fill"
                      case .silver: return "pawprint.circle.fill"
                      case .gold:   return "crown.fill" }
    }
    var dogTagReward: Int {
        switch self { case .bronze: return 5; case .silver: return 12; case .gold: return 25 }
    }
    var xpReward: Int {
        switch self { case .bronze: return 40; case .silver: return 90; case .gold: return 200 }
    }
    /// `nil` for Bronze — the first rung is a small, quick win, not a pack.
    var cardPack: CardPackType? {
        switch self { case .bronze: return nil; case .silver: return .star1; case .gold: return .star2 }
    }
}

// Anchored on a week of engaged play, using the economy model's own activity
// assumptions rather than feel: ~48 orders/day at level 30
// (`EconomySimulation.ordersPerDay`), a daily-challenge sweep on six days of
// seven, and roughly six quest claims. That banks about 575 points a week —
// orders contribute a little under two thirds, the task surfaces the rest.
// Bronze lands on day one, Silver mid-week, Gold asks for the whole week.
//
// `CarePointsTests` asserts all three properties against that same model, so
// these cannot drift into "unreachable" or "cleared by orders alone" unnoticed
// — the first draft of these numbers failed exactly that way and was caught.
let carePointsBronze = 120
let carePointsSilver = 320
let carePointsGold   = 520

// ── Coin rewards ──────────────────────────────────────────────
//
// All rescaled in Phase 2c against the new anchor: an *average* order pays
// roughly 400 coins, and a top-tier one 13,312. Each of these is a bonus on top
// of whatever the player does with the item, so none should rival the item's own
// value — but none should be a rounding error either, which is what they became.

/// Awarded in `triggerTopTierCelebration` when any chain reaches its top tier.
/// Rationale: recognises the achievement without competing with what the item
/// itself is worth (5,632 sold, 13,312 to an order). Was 10 — pure noise.
let coinsPerAmbassadorMerge = 500

/// Flat coin bonus for clearing all three daily tasks, on top of what each task
/// pays individually.
///
/// **Zero since schema v40, and that is a rebalance, not a removal.** This was
/// 400 (Phase 2c: "a day's engagement, worth about one average order") in a
/// world where the three daily slots paid *no per-slot coins at all* — it was
/// the entire daily coin channel. Schema v40's hand-in tasks pay per task, so
/// leaving 400 on top put the channel ~40% over its budget and dropped the
/// Sanctuary Map projection to 52.9 days against a 55-70 target
/// (`Spec_DailyHandInTasks.md` §5a).
///
/// The money moved rather than vanished: it now funds `dailyTaskCoinFloor`,
/// where it reaches the player as three visible per-card payouts instead of one
/// invisible lump that only landed on a perfect day. The sweep still pays its
/// dog tags, XP and Care Points — only the coin rider is zero.
///
/// Kept as a live dial rather than deleted: the sweep's coin path
/// (`checkAllDailyChallengesComplete`) still carries the event-bonus rider
/// `coinsPerDailyComplete`, and re-funding this line is a one-number change if
/// the streak ever needs its own coin reward back.
let coinsPerAllDailyChallenges = 0

/// Multiplier applied to the combined sell value when three top-tier tiles of one
/// species are exchanged together.
///
/// Rationale: this consumes three items outright, so it has to beat selling them
/// individually or it is a trap. It paid a flat 50 coins for three tiles worth
/// 5,632 each — destroying about 16,850 coins of value for anyone who used it.
/// A premium over the sell price makes the trio the best liquidity option for
/// three matching Ambassadors, which is what a "trio bonus" should mean.
let ambassadorTrioExchangeMultiplier = 1.25

// ── Weekly goal tiers ─────────────────────────────────────────

enum WeeklyGoalTier: Int, CaseIterable {
    case bronze = 0, silver, gold

    var baseCoinsNeeded: Int {
        switch self {
        case .bronze: return weeklyGoalBronzeCoins
        case .silver: return weeklyGoalSilverCoins
        case .gold:   return weeklyGoalGoldCoins
        }
    }
    var displayName: String {
        switch self { case .bronze: return "Bronze"; case .silver: return "Silver"; case .gold: return "Gold" }
    }
    var color: Color {
        switch self {
        case .bronze: return Color(red: 0.72, green: 0.45, blue: 0.18)
        case .silver: return Color(red: 0.58, green: 0.60, blue: 0.65)
        case .gold:   return Color(red: 0.85, green: 0.68, blue: 0.10)
        }
    }
    var sfSymbol: String {
        switch self { case .bronze: return "medal.fill"; case .silver: return "medal.fill"; case .gold: return "trophy.fill" }
    }
    /// Kibble in the base chest for this tier. Doubled by Ambassador Hall T2.
    var baseKibbleReward: Int {
        switch self { case .bronze: return 5; case .silver: return 10; case .gold: return 20 }
    }
    var dogTagReward: Int {
        switch self { case .bronze: return 3; case .silver: return 6; case .gold: return 10 }
    }
    /// Number of Toolboxes placed on the board (or distributed directly) as part of this chest.
    var toolboxCount: Int {
        switch self { case .bronze: return 0; case .silver: return 1; case .gold: return 2 }
    }
    /// Board items paid out by this chest — recirculation (Phase 2, Task 2.3b).
    var boardItemCount: Int {
        switch self { case .bronze: return 1; case .silver: return 1; case .gold: return 2 }
    }
    /// How far below `deepestUnlockedTier` this chest's items land. Lower is richer.
    var boardItemTierOffset: Int {
        switch self { case .bronze: return 4; case .silver: return 3; case .gold: return 2 }
    }
    var xpReward: Int {
        switch self { case .bronze: return 15; case .silver: return 35; case .gold: return 75 }
    }
}

// ── Dog Tag → Kibble exchange ─────────────────────────────────

/// A single Dog Tag → Kibble exchange offer.
///
/// Phase 2 (Task 2.4) reversed the shape. It used to be a *volume discount*
/// (40→100, 80→240, 120→480 — 2.5, 3.0, then 4.0 kibble per tag), which rewarded
/// bulk absorption and let a paying player flatten the pacing curve at will.
///
/// The reference games do the opposite: an escalating ladder for an identical
/// amount of energy, resetting daily, which caps how much cheap energy anyone can
/// absorb per day. That cap is what protects the pacing curve.
struct DogTagKibbleExchange {
    let dogTagCost: Int
    /// Kibble this rung is worth: the credit for a plain rung, the crate's raw value
    /// (every piece collected, nothing merged) for a crate rung.
    let kibbleGain: Int
    /// 0-based position in today's ladder.
    let purchaseIndex: Int
    /// True when the rung puts a Kibble Crate on the board instead of crediting kibble
    /// (specs/Spec_CardsAndChests.md §4.2). The view-model performs it, because placement
    /// needs the board.
    let isCrate: Bool
    var label: String { "\(dogTagCost) Dog Tags → \(rewardLabel)" }
    /// What the rung delivers, as the refill sheet and the Shop show it.
    var rewardLabel: String {
        isCrate ? "Kibble Crate ×\(kibbleCrateCharges)" : "+\(kibbleGain) Kibble"
    }

    /// A plain rung buys this much kibble.
    static let kibblePerExchange = 100
    /// Tag cost of the two opening credit rungs (purchases 1 and 2).
    static let openingCreditCosts = [15, 30]
    /// The 3rd purchase: a crate that ties rung 2's tags per kibble (36 for 120 = 30 for 100).
    static let firstCrateCost = 36
    /// Every credit rung from the 4th on, and the price floor the discounts end at.
    static let flatCreditCost = 60
    /// Crate rungs from the 5th on, every second purchase: ties the flat rung (72 for 120 = 60 for 100).
    static let repeatCrateCost = 72
    /// Purchases that still carry a discount (the 1st to the 3rd); from the 4th the rate is flat.
    static let discountedRungCount = 3

    /// The offer a player with `purchasesToday` exchanges already made would see:
    /// credit, credit, crate, credit, then crate on every second purchase (5th, 7th, ...).
    static func offer(purchasesToday: Int) -> DogTagKibbleExchange {
        let i = max(0, purchasesToday)
        let crateRaw = kibbleCrateCharges * kibbleCurrencyValue(tier: kibbleCrateTier)
        let crate: DogTagKibbleExchange? = {
            if i == 2 {
                return DogTagKibbleExchange(dogTagCost: firstCrateCost, kibbleGain: crateRaw,
                                            purchaseIndex: i, isCrate: true)
            }
            if i >= 4 && i % 2 == 0 {
                return DogTagKibbleExchange(dogTagCost: repeatCrateCost, kibbleGain: crateRaw,
                                            purchaseIndex: i, isCrate: true)
            }
            return nil
        }()
        if let crate { return crate }
        let cost = i < openingCreditCosts.count ? openingCreditCosts[i] : flatCreditCost
        return DogTagKibbleExchange(dogTagCost: cost, kibbleGain: kibblePerExchange,
                                    purchaseIndex: i, isCrate: false)
    }

    /// True once the discounts are used up and the rate is flat (the 4th purchase onward).
    var isAtFlatRate: Bool { purchaseIndex >= Self.discountedRungCount }
}

// ── Dog Tag store stock (Phase 2, Task 2.3c) ──────────────────

/// One purchasable board item in the daily Dog Tag store. Stock is 1 by design;
/// `purchased` is what enforces it until the next daily rotation.
struct DogTagStoreSlot: Codable, Equatable, Identifiable {
    var id = UUID()
    var chainID: ChainID
    var tier: Int
    var priceDogTags: Int
    var purchased: Bool = false
}

let kibbleRegenCap            = 100
let kibbleRegenSecs           = 120
// A new game starts at the regen cap, as Gossip Harbor does (measured: 100, and its
// player never reached zero in a 26-minute first session). Was 20 until 17 Nov 2026.
let startingKibble            = 100
let totalInventorySlots       = 18
let freeInventorySlots        = 6
let inventoryRow1Cost         = 10
let inventoryRow2Cost         = 25
let totalProducerOverflowSlots = 4   // Phase 3: overflow for producers retired before slot unlocks
let spotlightWeeklyGoal    = 10
let adoptionSkipCost       = 2   // kibble cost to skip an order you don't want

// ── Rewarded ads ──────────────────────────────────────────────
let maxDailyAdWatches      = 4   // ads available per day (resets at 09:00 UTC)
let adKibbleReward         = 25  // kibble granted per completed ad watch

// ── Monetization gate (D7 / Phase 3, Task 3.4) ──────────────────
//
// "Session-one monetization silence": no offer, no ad, no store push until
// the player has both felt a genuine wall AND reached this level — whichever
// of the two happens later. A level-1 player who empties their starting
// kibble in the first few minutes hasn't earned a "genuine" wall yet; a
// level-5 player who's never run dry hasn't felt scarcity yet either.
let monetizationUnlockLevel = 5

// ── Loyalty Club ─────────────────────────────────────────────
let loyaltyClubLevelRequirement = 20

struct LoyaltyReward {
    let kibble: Int
    let dogTags: Int
    let cardPack: CardPackType?
    let label: String
}

let loyaltyClubCycle: [LoyaltyReward] = [
    LoyaltyReward(kibble: 25, dogTags: 0,  cardPack: nil,    label: "Day 1"),
    LoyaltyReward(kibble: 15, dogTags: 3,  cardPack: nil,    label: "Day 2"),
    LoyaltyReward(kibble: 30, dogTags: 0,  cardPack: .star1, label: "Day 3"),
    LoyaltyReward(kibble: 20, dogTags: 5,  cardPack: nil,    label: "Day 4"),
    LoyaltyReward(kibble: 40, dogTags: 0,  cardPack: nil,    label: "Day 5"),
    LoyaltyReward(kibble: 15, dogTags: 8,  cardPack: nil,    label: "Day 6"),
    LoyaltyReward(kibble: 50, dogTags: 10, cardPack: .star2, label: "Day 7 ★"),
]

// ── Sanctuary Pass ────────────────────────────────────────────
let passDailyKibble        = 20    // kibble granted on each daily pass claim
let passKibbleMultiplier   = 1.5   // multiplier applied to all claimed kibble rewards

// ── Board themes (specs/Spec_BoardThemes.md) ─────────────────────
// Built Sanctuary areas needed to unlock the two non-starter themes. Mine,
// not measured: reachable (the map has 15) without being session-one.
let boardThemeAutumnAreas  = 3
let boardThemeBlossomAreas = 6

// ── Trophy pages (specs/Spec_GoldenBallTrophyPage.md) ────────────
// Mine, not measured: a completed top-tier sub-object can fill a slot on its
// family's page instead of being applied or converted. Check against the coin
// economy before launch.
let trophySlotsPerFamily   = 5
let trophySlotCoins        = 100   // paid for each slot filled
let trophyPageBonusCoins   = 500   // one-time, on filling the last slot

// ── Parallel Board energy (Phase 6b, Task 3.2) ──────────────────
// First-cut numbers, not derived from a model — see Spec_Phase6b_ParallelBoard.md §4.
let parallelBoardEnergyCap      = 30
let parallelBoardEnergyRegenSecs = 90   // full refill in 45 minutes

// Main-board orders feed it (specs/Spec_ParallelOrderEnergy.md — this pair, unlike
// the numbers above, WAS run through the economy model, 9 Oct 2026).
/// Energy a claimed main-board order adds while a Parallel Board event is live.
let parallelBoardEnergyPerOrder = 1
/// Most energy the pool will bank, above the regen cap. Regen alone never takes
/// it past `parallelBoardEnergyCap`; only the order bonus can.
let parallelBoardEnergyBankCap  = parallelBoardEnergyCap * 2

// ── Parallel Board grid + generator (Phase 6b, Task 3.3) ────────
// Same first-cut posture as the energy constants above.
let parallelBoardRows          = 5
let parallelBoardCols          = 5   // 25 cells, fully unlocked from the start — no row-progression
let parallelBoardGeneratorCost = 2   // energy per tap — 15 generations per full energy bar

// ── Parallel Board progress (Phase 6b, Task 3.5) ─────────────────
// No economy model run for this one either — the doc's §4 covers the
// board/energy numbers but not this; a genuinely new first-cut estimate.
let parallelBoardTokensPerCompletion = 10   // per top-tier item, no rider/chance layer needed

// ── Reward Ladder (Phase 6b, Task 3.1) ────────────────────────────
/// Fixed, not date-stamped — the ladder isn't a calendar event instance,
/// just one permanent ProgressTrackRegistry entry (see
/// specs/Spec_Phase6b_RewardLadder.md §0/§2). Real registry content (the 6
/// rungs) lands in Task 3.5.
let rewardLadderTrackID = "reward_ladder"

// ── Board dimensions (fixed — never changes at runtime) ──────
let boardRows = 9   // 9 rows × 7 cols = 63 positions; bottom 6 rows start locked
/// `deepestUnlockedTier` (PlayerProgression) required to unlock each board row
/// (by index). Rows 0–2 start unlocked. Gated on merge tier rather than player
/// level (Gap_Analysis_Round2 §2, C-1): deeper tiers need more staging space,
/// so the reward should arrive with the need, not on a schedule decoupled
/// from it. Open at 3 rows / 21 cells / 33%, full board at tier 10.
let boardRowUnlockTiers: [Int: Int] = [3: 2, 4: 4, 5: 6, 6: 8, 7: 9, 8: 10]

/// Phase 4, Task 4.2: every cell in a locked row is pre-seeded with a visible
/// Kibble-chain cache at this tier, released (made interactive) the instant
/// the row unlocks — `checkTierUnlock` only flips `isUnlocked`; the cache is
/// already sitting there. Authored per row, not derived: deeper unlocks get a
/// richer cache.
let lockedRowCacheTier: [Int: Int] = [3: 0, 4: 0, 5: 1, 6: 1, 7: 2, 8: 3]

// ── Gameplay scaling helpers (package-internal so tests can reach them) ──────

/// Maximum material tier that drops from a Toolbox at `level`.
/// Scales from tier 1 at level 1 up to tier 5 at level 20+, so late-game
/// players collect higher-tier materials and the area grind stays proportional.
func toolboxMaxTier(forPlayerLevel level: Int) -> Int {
    min(5, level / 5 + 1)
}

/// Maximum 0-based animal tier that adoption orders should request at `level`.
/// Early players never receive orders for stages they can't realistically reach,
/// preventing the frustration of watching orders expire unfilled.
///
/// **Phase 2 dial.** Together with `orderDifficultyBands` this is the primary control on
/// the demand/supply ratio — see `EconomySimulation`. Retuned in Phase 2 because
/// under neutral pricing a tier-14 item costs 16,384 kibble (~22 days of a
/// player's entire income); the pre-Phase-2 table was written for the old world
/// where the ×8 multiplier sold tier-7 items for 8 kibble.
func maxAchievableOrderTier(forPlayerLevel level: Int) -> Int {
    switch level {
    case 1...3:   return 2
    case 4...6:   return 3
    case 7...9:   return 4
    case 10...20: return 5
    case 21...30: return 6    // holds through L30 — ratio ~0.56
    case 31...40: return orderMaxTierLevels31to40    // Q21 option B (D14): one step lower than the D12 cap of 9
    case 41...50: return 10   // unchanged by D14
    default:      return orderMaxTierLevel51Plus      // Q21 option B (D14): one step lower than the D12 cap of 11
    }
}

/// An order slot's fixed difficulty (Phase 5, Task 5.1). Replaces the old
/// uniform tier roll — every slot now draws from its own difficulty's band
/// instead of all slots sharing one distribution, so the board can never show
/// (say) four easy orders at once by chance.
enum OrderDifficulty: String, Codable, CaseIterable {
    case easy, medium, hard
}

/// The fixed per-slot difficulty spread: slot 0 is always easy, slots 1-2
/// medium, slot 3 hard. Slots beyond the base 4 (granted by Sanctuary Map
/// upgrades) repeat the same pattern.
let orderSlotDifficultyPattern: [OrderDifficulty] = [.easy, .medium, .medium, .hard]

/// Per-difficulty tier-weighting table: `(probability, tiers)`, probabilities
/// summing to 1 within each difficulty. A tier above `maxAchievableOrderTier`
/// collapses onto it, same as before.
///
/// **Phase 5 dial**, superseding the old `orderTierBands` — shared by
/// `AdoptionBoard.generateOrder` and `EconomySimulation` so the model can never
/// drift from what the game generates. `.hard` keeps the shape of the old top
/// three bands (still mostly tier 5-6, only occasionally the true top of the
/// chain) rather than jumping straight to the deepest tier every time a hard
/// slot regenerates — a *guaranteed* hard order is a much bigger demand lever
/// than the old ~6% chance of drawing one, so it stays weighted toward the
/// cheaper end of "hard."
let orderDifficultyBands: [OrderDifficulty: [(probability: Double, tiers: [Int])]] = [
    .easy:   [(1.000, [0, 1])],
    .medium: [(1.000, [2, 3])],
    .hard:   [(0.750, [4, 5]), (0.130, [6, 7]), (0.090, [8, 9]), (0.030, [10, 11])],
]

// ── Order baskets (schema v37) ────────────────────────────────
//
// How many distinct items a slot's order asks for. Tied to the existing
// per-slot difficulty rather than a new axis, so the easy/medium/medium/hard
// spread already guaranteed by `orderSlotDifficultyPattern` also controls
// basket size: the easy slot stays a single ask, the hard slot is always a
// real basket.
let orderBasketLineCounts: [OrderDifficulty: ClosedRange<Int>] = [
    .easy:   1...1,
    .medium: 1...2,
    .hard:   2...3,
]

extension OrderDifficulty {
    /// The band an order's *additional* basket lines draw from — one step
    /// easier than the order's headline difficulty.
    ///
    /// Deliberately not the same band. Rolling every line from `.hard` would
    /// roughly triple a hard order's kibble cost (expected cost per hard line
    /// is ~111 kibble against ~6 for medium), swinging the demand/supply ratio
    /// the Phase 2 model is tuned around — see `EconomySimulation` and the
    /// ratio-curve assertions in `EconomyTests`.
    ///
    /// The extra lines still earn their place: a basket forces the player to
    /// hold several *different* items on a crowded board at once, across more
    /// than one chain. Board space and attention are the real cost of a basket,
    /// not kibble. If baskets should bite harder economically too, this is the
    /// one place to change.
    var basketFillerDifficulty: OrderDifficulty {
        switch self {
        case .easy, .medium: return .easy
        case .hard:          return .medium
        }
    }
}

/// Total kibble cost of building everything an order asks for.
func orderBuildCost(lines: [OrderLine]) -> Int {
    lines.reduce(0) { $0 + buildCost(tier: $1.tier, count: $1.count) }
}

/// Coins an order pays for a whole basket — the same coins-per-kibble rate the
/// single-item formula uses, applied to the summed cost of every line. A
/// three-line basket therefore pays roughly three times a one-line order, and
/// the Phase 2 rate is preserved exactly rather than re-tuned.
func orderCoinPayout(lines: [OrderLine], spreadFactor: Double = 1.0) -> Int {
    max(1, Int((Double(orderBuildCost(lines: lines))
                * coinsPerKibbleOfOrder * spreadFactor).rounded()))
}

/// What the whole basket would fetch if its items were sold outright instead.
/// The payout must always beat this, or filling orders is a trap.
func orderSellValue(lines: [OrderLine]) -> Int {
    lines.reduce(0) { $0 + animalSellValue(tier: $1.tier) * $1.count }
}

// ── Daily hand-in tasks (Spec_DailyHandInTasks.md) ────────────
//
// Deliberately derived from the order tables above rather than given their own
// bands. Daily tasks and adoption orders are the game's two item-demand
// channels; giving each its own tier distribution is how the two drift apart
// in `EconomySimulation` and stop being comparable.

/// The fixed per-slot difficulty of the three daily tasks. Fixed for the same
/// reason `orderSlotDifficultyPattern` is: a day must never roll three easy
/// tasks (or three hard ones) by chance.
let dailyTaskSlotDifficulties: [QuestDifficulty] = [.easy, .medium, .hard]

extension QuestDifficulty {
    /// The order difficulty band a daily task of this difficulty draws its
    /// tiers and line count from. `.legendary` never reaches a daily slot
    /// (`dailyTaskSlotDifficulties` tops out at `.hard`) but maps to `.hard`
    /// so the mapping is total.
    var dailyTaskOrderBand: OrderDifficulty {
        switch self {
        case .easy:                 return .easy
        case .medium:               return .medium
        case .hard, .legendary:     return .hard
        }
    }
}

/// Multiplier on the order-rate payout for a daily task's basket.
///
/// **Swept through `EconomySimulation` 4 Sep 2026** (see `Spec_DailyHandInTasks.md`
/// §5a), which is how it moved off its unswept 1.0. The sweep found the channel
/// ~40% over its coin budget: at 1.0 the Phase 2c map projection fell to 52.9
/// days against a 55-70 day target, because PawSanctuary's orders credit on
/// *merge* and never consume, so the same kibble earns twice — once as order
/// coins when the creature is built, once again as task coins when it is handed
/// in. Nothing offsets it.
///
/// 0.75 with `dailyTaskCoinFloor` lands the whole curve back inside the band
/// (L45 56.1 days, L60 55.1). It is lower than 1.0 while the *cards pay more* —
/// the floor below is where the money went.
let dailyTaskCoinMultiplier = 0.75

/// Minimum coins one daily task pays, before the ±`orderCoinSpread` jitter.
///
/// **Deliberately breaks the strict build-cost proportionality orders use**, and
/// that is the point. A task's cost is `2^tier`, so under pure proportionality
/// the easy slot — which always draws tiers 0-1, at every player level — paid 10
/// coins at level 60, the medium slot 44, and the hard slot took 93% of the
/// channel. Two of the three cards were never worth pressing, and no multiplier
/// fixes that: doubling it makes the easy card pay 20.
///
/// The floor is what makes every card worth pressing at every level, and it
/// costs the endgame nothing — at L45 the hard slot's proportional payout is
/// ~3.4x the floor, so the floor never binds where the map projection is
/// anchored. It binds hardest at L1-30, exactly where the old numbers looked
/// derisory. Hard's share of the channel drops from 93% to ~66%.
let dailyTaskCoinFloor = 150

/// Coins a daily task pays for surrendering its whole basket.
///
/// The floor is applied *before* the spread, so a floored task still jitters
/// like any other rather than reading as a suspiciously exact 150 on every card.
func dailyTaskCoinPayout(lines: [DailyTaskLine], spreadFactor: Double = 1.0) -> Int {
    let kibble = lines.reduce(0) { $0 + buildCost(tier: $1.tier, count: $1.count) }
    let proportional = Double(kibble) * coinsPerKibbleOfOrder * dailyTaskCoinMultiplier
    return max(1, Int((max(Double(dailyTaskCoinFloor), proportional) * spreadFactor).rounded()))
}

/// What a daily task's basket would fetch if sold outright. The payout must
/// always beat this — same invariant `orderSellValue` enforces for orders, and
/// it bites harder here because a daily task genuinely takes the creatures.
func dailyTaskSellValue(lines: [DailyTaskLine]) -> Int {
    lines.reduce(0) { $0 + animalSellValue(tier: $1.tier) * $1.count }
}

// ── Spawn multiplier pricing ──────────────────────────────────
//
// The multiplier selects the item LEVEL (×1/×2/×4/×8 → level 1/2/3/4) and a tap
// costs the multiplier in kibble (1/2/4/8). That equals `2^tier`, the item's
// merge-input worth, so no multiplier buys progress at a discount.
// D2, restored by D17 (25 Nov 2026), which supersedes D16's levels 1/2/4/8:
// those made ×8 an 8-kibble purchase of a 128-kibble item.

/// Kibble cost of one spawner tap at `multiplier`: the multiplier itself.
/// Unrecognised values fall back to 1, matching `spawnTierIndex`.
func spawnTapCost(forMultiplier multiplier: Int) -> Int {
    switch multiplier {
    case 1, 2, 4, 8: return multiplier
    default:         return 1
    }
}

/// Maps a spawn multiplier (1 / 2 / 4 / 8) to the 0-based tier it produces.
/// ×1 → level 1, ×2 → level 2, ×4 → level 3, ×8 → level 4 (tiers 0 / 1 / 2 / 3).
/// Total by construction: any unrecognised value falls back to tier 0.
func spawnTierIndex(forMultiplier multiplier: Int) -> Int {
    switch multiplier {
    case 1:  return 0
    case 2:  return 1
    case 4:  return 2
    case 8:  return 3
    default: return 0
    }
}

// ── Bonus spawn layer (Phase 4, Task 4.3) ────────────────────
//
// "The bonus layer is an accelerant dressed as a reward" (Merge2_Reference_
// Blueprint.md §4, measured [M]): "Lucky!"/"Legendary!" bonus spawns fire
// only on boosted taps (×2/×4/×8), never at ×1. Gating the bonus behind the
// multiplier pushes players toward bigger, faster-draining taps — the
// generosity is real, but so is the acceleration.

/// Chance of a bonus extra spawn, keyed by the multiplier's tier index
/// (0/1/2/3 for ×1/×2/×4/×8). Zero at ×1 by construction — that's the point.
/// Flat across boosted taps (D18, 25 Nov 2026): the economy model counts the
/// bonus, and a higher chance on ×4 or ×8 either removed the kibble wall or
/// made the demand ratio dip when that multiplier unlocked.
func bonusSpawnChance(forMultiplierTier tierIndex: Int) -> Double {
    tierIndex == 0 ? 0.00 : boostedBonusSpawnChance
}

/// The bonus chance on every boosted tap (×2/×4/×8).
let boostedBonusSpawnChance = 0.10

/// Share of triggered bonuses that roll "Legendary!" (one tier richer) rather
/// than the common "Lucky!" (matches the tap's own tier).
let legendaryBonusShare = 0.15

// ── Bubble mechanic (Phase 4, Task 4.4) ──────────────────────
//
// "Bubble: on merge, with probability p, the output is encased. Opened by
// rewarded video (capped ~3/day) or gems, and decays into a lesser reward if
// left. Converts a moment of success into a decision at the instant the
// player feels good. It must decay into something — punishing non-payment
// breaks the genre's core rule." (Merge2_Reference_Blueprint.md §23, measured)
//
// Two states only, not a continuous curve: poppable-for-full-value until
// `bubbleDecaySeconds` elapses, then a single lesser value forever after.
// The decision is made once, at bubble-creation time — "pop now, or risk it."

/// Chance a below-top-tier animal merge gets bubbled instead of landing
/// normally. Top tier is excluded — it has its own Ambassador celebration.
/// Also gated by `bubbleMinTier` and quest/order relevance — see `maybeBubbleMergedItem`.
let bubbleChance = 0.15

/// Minimum 0-based tier before a merge result is eligible to bubble at all — merges
/// below this always land normally. Keeps the mechanic out of the first few stages of
/// every family, before a player has learned the core loop. (Design tuning call,
/// 4 Aug 2026 — the mechanic itself, and the ad/Dog-Tags pop it's gated behind, stay
/// as designed per `Merge2_Reference_Blueprint.md §23`; only the frequency/targeting
/// changed.)
let bubbleMinTier = 5

/// How long a bubble stays poppable for full value before decaying.
let bubbleDecaySeconds: Double = 600   // 10 minutes

/// Coin value fraction once a bubble has decayed — never zero.
let bubbleDecayFloor = 0.50

/// Dog Tags to pop a bubble instantly, scaled like the Dog Tag store's
/// tier-based pricing rather than a flat fee.
func bubblePopDogTagCost(tier: Int) -> Int { 3 + tier }

/// True when landing this (chainID, tier) would help complete an active order or
/// quest — i.e. bubbling it would obstruct near-term progress rather than just
/// interrupt a routine merge. Only items meeting this bar are eligible to bubble
/// once past `bubbleMinTier` (design tuning call, 4 Aug 2026). A free function, not
/// a `MergeBoardViewModel` method, so it's unit-testable against constructed
/// orders/quests without needing a full ViewModel instance.
///
/// - An order (persistent slot or the urgent order) wanting exactly this chain+tier.
/// - An active quest working this exact chain (`.mergeInChain`) — any further merge
///   of it is material toward that quest, not just this one landing spot.
/// - An active quest whose `.reachTier` target is exactly this tier — reaching a
///   *further* tier from here needs this piece free to merge again.
func isBubbleEligibleForQuestOrOrder(chainID: ChainID, tier: Int,
                                     orders: [AdoptionOrder], urgentOrder: AdoptionOrder?,
                                     quests: [Quest]) -> Bool {
    if orders.contains(where: { $0.wantedChainID == chainID && $0.wantedTier == tier }) { return true }
    if let urgent = urgentOrder, urgent.wantedChainID == chainID, urgent.wantedTier == tier { return true }
    return quests.contains { quest in
        guard !quest.isComplete else { return false }
        switch quest.goal {
        case .mergeInChain(let id, _):           return id == chainID
        case .reachTier(let category, let t, _): return category == .animal && t == tier
        default:                                 return false
        }
    }
}

/// Kibble cost of spawning a tier-`tier` item: `2^tier`, the item's merge-input worth.
func spawnCost(forTier tier: Int) -> Int { 1 << max(0, tier) }

/// Top 0-based tier of every animal chain, derived from the chain length
/// (12 tiers as of Phase 2b, so 11) rather than written as a literal, so the
/// fifteen-tier change has one place to move (Spec_FifteenTiers.md §9 Task 1).
/// Every family has the same length; `AnimalChainTopTierTests` pins that.
/// Deliberately no Ambassador constant here: what counts as the Ambassador is
/// on hold (owner Q3).
let animalChainTopTier = AnimalSpecies.dog.tierNames.count - 1

/// Phase 2c §5: the "mid-tier" band for the sell-vs-order contextual nudge —
/// low enough to exclude the starter tiers (trivially cheap either way), high
/// enough to exclude the top-tier Ambassador zone (already surfaced via the
/// trio exchange).
let sellVsOrderNudgeTierRange = 3...8

// ── Recirculation (Phase 2, Task 2.3) ─────────────────────────
//
// Under neutral pricing a Stage-15 item costs 16,384 kibble — roughly 22 days of
// a player's *entire* income — so deep tiers cannot be reached by tapping and
// must arrive as items. These are the dials for how much comes back.

/// How far below `deepestUnlockedTier` a granted board item lands.
/// Offset 2 = a quarter of the player's current frontier item.
let recirculationTierOffset = 2

/// Absolute ceiling on any `deepestUnlockedTier`-relative item grant.
///
/// Without this the grant channel is *exponential in tenure*: item worth is `2^tier`,
/// so pegging the payout a fixed number of tiers below the player's frontier doubles
/// it every time they advance one stage. The Phase 2 model showed a deepest-14 player
/// receiving ~7,600 kibble-equivalent per day from Board Item Grants alone, against a
/// total daily income of ~745 — the same unbounded-faucet shape Task 2.2 removed from
/// Spawner Refill, just denominated in items.
///
/// Re-derived in Phase 2b against the 12-tier chain, where the top item costs 2,048
/// rather than 16,384. Tier 6 (64 kibble) keeps the channel meaningful for shallow
/// players — where `deepest − 2` is the binding term — while stopping it outrunning
/// demand in the endgame.
let recirculationMaxItemTier = 6

/// How far below an order's own `wantedTier` its board-item reward lands.
/// Always a fraction of what the order asked for, never the whole thing.
let orderRewardTierOffset = 3

/// One order in this many carries a board-item reward.
let orderBoardItemFrequency = 3

/// Phase 5, Task 5.3: the hard-difficulty slot always carries a material reward
/// too, giving the Sanctuary Map's wood/metal/cement economy a second, reliable
/// faucet alongside quest-driven Toolboxes (today's only source). Deterministic
/// rather than a chance roll, matching the reference blueprint's per-difficulty
/// payout table (easy/medium → COIN, hard → PART) — "its own bottleneck" means
/// dependable, not rare.
///
/// No material-economy model exists yet (unlike the coin economy's
/// `EconomySimulation`), so this quantity/tier is a conservative first cut, not
/// an empirically derived one: 1 item, discounted `materialRewardTierOffset`
/// tiers below what a same-level Toolbox could roll (`toolboxMaxTier`), so a
/// hard order never outpaces the existing Toolbox channel — it supplements it.
let materialRewardCount = 1
let materialRewardTierOffset = 2

// ── Dog Tag store (Phase 2, Task 2.3c) ────────────────────────

/// Board items purchasable with Dog Tags — 3 slots, rotating daily, stock 1 each.
/// Tiers span `deepestUnlockedTier - 4` … `deepestUnlockedTier - 1`.
let dogTagStoreSlotCount   = 3
let dogTagStoreMinOffset   = 4   // deepest − 4 is the cheapest slot on offer
let dogTagStoreMaxOffset   = 1   // deepest − 1 is the dearest
/// Price for the cheapest tier on offer, then +step per tier above it.
/// Anchored against the measured reference band of ~9–70 gems per item.
let dogTagStoreBasePrice   = 15
let dogTagStorePriceStep   = 18

/// Paid reroll price (Gap_Analysis_Round2 3.2). Deliberately priced well below
/// `dogTagStoreBasePrice` — the cheapest slot on offer — so a reroll reads as
/// an impulse buy, not a commitment: every reroll is a fresh shot at the item
/// the player actually wants. The cheapest meaningful Dog Tag sink available.
let dogTagStoreRefreshCost = 5

/// Wildcard price (Gap_Analysis_Round2 3.5). Deliberately well above
/// `dogTagStoreBasePrice`/`dogTagStorePriceStep`'s entire range (max 69,
/// see `DogTagStore.price`) — a wildcard beats any single Item Store slot
/// outright, since the player picks which item it becomes, so it has to cost
/// more than the dearest one. A considered purchase, not an impulse.
let wildcardCostDogTags = 100

// ── The coin economy (Phase 2c) ───────────────────────────────
//
// Coins gate the Sanctuary Map — 291,900 coins across 61 entries — which is the
// game's forever goal. Phases 2 and 2b modelled kibble only; coins were never
// modelled, and the two tables that happened to exist put selling at ~6,500
// coins/day against ~145/day from everything else combined. Selling *was* the
// coin economy, and it is taught nowhere.
//
// Both channels now pay, in proportion to what an item cost to build:
//
//   Fulfil an order  →  6.50 coins per kibble   the efficient path; needs a
//                                                matching order, so costs patience
//   Sell an animal   →  2.75 coins per kibble   instant liquidity, ~2.4× worse
//
// A flat ratio at every tier is deliberate: no tier is relatively better to sell,
// so there is no farming incentive anywhere on the chain, and the tradeoff reads
// the same wherever the player is — always about 2.4× for waiting.
//
// The 6.5 anchor comes from the target of a ~60-day full map build-out:
//   291,900 ÷ 60 days = ~4,865 coins/day, ÷ ~745 kibble/day of orders = ~6.5.

/// Coins paid per kibble of build cost when an adoption order is fulfilled.
let coinsPerKibbleOfOrder = 6.5

/// Coins paid per kibble of build cost when an animal is sold.
let coinsPerKibbleOfSale = 2.75

/// Random spread applied to order payouts so they don't read as mechanical.
/// Small enough that the worst order still beats the best sale by a wide margin.
let orderCoinSpread = 0.10

// ── Piggy bank (Gap_Analysis_Round2 3.4) ───────────────────────
//
// Passive accumulator: a fraction of every coin gain is *also* skimmed in here,
// on top of the direct reward, so it never competes with the coin economy above —
// it's a free bonus layer, not a redistribution of it. Paid to crack once full.

/// Fraction of every `earnCoins` amount skimmed into the bank.
let piggyBankSkimRate = 0.10

/// Fill cap; the bank can only be cracked once full. Anchored against the
/// ~4,865 coins/day target above — a 10% skim fills this in about a day of
/// average play, so cracking reads as a once-a-day top-up, not an instant tap.
let piggyBankCap = 500

/// Dog Tag price to crack a full bank. The coins inside cost the player nothing
/// to accumulate, so any price is a bargain — kept near `dogTagStoreRefreshCost`
/// rather than the store's item prices, since this is a sink on the same impulse
/// tier, not a considered purchase.
let piggyBankCrackCostDogTags = 20

// ── Free chest (Gap_Analysis_Round2 3.6) ───────────────────────
//
// "Free with a wait — a soft speed-up sink carrying no purchase pressure."
// Pairs with 3.3: the reward is a toolbox item, open now for a small payout
// or merge for a bigger one.

/// Hours between free chests. ~2-3 a day for an active player — often enough
/// to be worth checking back for, rare enough to stay a bonus, not a loop.
let freeChestCooldownHours = 4.0

/// Dog Tag price to skip the remaining wait. Kept near `dogTagStoreRefreshCost`
/// (5) rather than scaled to the wait itself — "soft," an impulse for a player
/// already in the shop, not a real alternative to waiting.
let freeChestSkipCostDogTags = 10

/// Seconds a spawned item takes to arc from its producer to its cell
/// (specs/Spec_SpawnFlight.md). Measured at 80-120 ms in the reference titles.
let spawnFlightDuration = 0.11

// Merge phases 1–2, "Tier B" (specs/Spec_BoardAnimation_Draft.md §1, §8).
// Proposed from §1's measured phase durations; owner to confirm by feel (§8f Q1).

/// Merge phase 1: the two sources slide together. Reference measured ~0.06s.
let mergeSlideDuration = 0.06
/// Merge phase 2: both shrink toward a point. Reference measured 0.06–0.12s.
let mergeImplodeDuration = 0.09
/// The whole pre-burst window; the Tier A pop is meant to fire when it ends (§8 task 8.3).
let mergeImplosionDuration = mergeSlideDuration + mergeImplodeDuration   // 0.15
/// Scale the sources shrink to at the tightest frame (reference: ~25%).
let mergeImplodeMinScale = 0.25

// Family spawner cooldown (specs/Spec_SpawnerCooldown.md, decided 9 Oct 2026).
// Per spawner: every `familySpawnerCooldownKibble` kibble it has spent starts a
// `familySpawnerCooldownSeconds` wait, skippable for Dog Tags. The skip price is
// a tuning guess, to revisit with play data.

/// Kibble one family spawner spends before it cools down.
let familySpawnerCooldownKibble = 150

/// Length of that cooldown, in seconds.
let familySpawnerCooldownSeconds = 30.0

/// Dog Tag price to skip a family spawner's remaining cooldown.
let familySpawnerCooldownSkipDogTags = 2

/// Kibble cost to build one item at `tier`, times `count` — the quantity both
/// coin channels are denominated in.
func buildCost(tier: Int, count: Int = 1) -> Int {
    spawnCost(forTier: tier) * max(1, count)
}

/// Coins an adoption order pays for the items it asks for.
/// `spreadFactor` is 1.0 for the nominal payout; `generateOrder` randomises it
/// within ±`orderCoinSpread`.
///
/// Proportional rather than a hand-tuned table on purpose: the order tier
/// distribution has already been re-swept twice (Phases 2 and 2b), and a formula
/// stays correct across a re-sweep where a table would need re-deriving.
func orderCoinPayout(tier: Int, count: Int = 1, spreadFactor: Double = 1.0) -> Int {
    max(1, Int((Double(buildCost(tier: tier, count: count))
                * coinsPerKibbleOfOrder * spreadFactor).rounded()))
}

/// Coins paid for selling one animal at `tier`.
func animalSellValue(tier: Int) -> Int {
    max(1, Int((Double(spawnCost(forTier: max(0, tier))) * coinsPerKibbleOfSale).rounded()))
}

/// The sell table, derived rather than authored so it cannot drift from the rate
/// or from the chain length. Tier 0 → 3 coins, tier 11 → 5,632.
let animalSellValues: [Int] = (0...animalChainTopTier).map { animalSellValue(tier: $0) }

// ── Currency chains (Phase 4, Task 4.1) ──────────────────────────
//
// Kibble and Coin merge chains that spawn on the board via family spawners —
// tap to collect the current tier's value, or merge two for a richer one.
// Value pattern follows the measured reference (Merge2_Reference_Blueprint.md
// §21): "Coin (Lvl 1) collects 1; Coin (Lvl 3) collects 7" — tier t (0-indexed)
// collects 2^(t+1) - 1, not a clean doubling. Every merge is worth strictly
// more than the sum of its two inputs, which is what makes "merge for a
// better rate, or collect now for liquidity" a genuine decision rather than
// a wash.
let currencyChainTierCount = 6

func currencyChainBaseValue(tier: Int) -> Int { (1 << (max(0, tier) + 1)) - 1 }

/// Kibble granted when a Kibble-chain item at `tier` is collected.
/// Tier 0 → 1, tier 5 (top) → 63 — roughly two hours of passive regen at cap.
func kibbleCurrencyValue(tier: Int) -> Int { currencyChainBaseValue(tier: tier) }

/// Coins granted when a Coin-chain item at `tier` is collected. Scaled by the
/// same per-kibble sell rate as animals (Phase 2c) so this reads as a small
/// side faucet, not a rival to orders/selling. Tier 0 → 3, tier 5 (top) → 173.
func coinCurrencyValue(tier: Int) -> Int {
    max(1, Int((Double(currencyChainBaseValue(tier: tier)) * coinsPerKibbleOfSale).rounded()))
}

// ── XP constants ──────────────────────────────────────────────
let xpPerMergeBase     = 5    // multiplied by srcItem.stage.rawValue in code
let xpPerRescue        = 2    // player-initiated rescue (kibble spend)
let xpPerOrderFulfil   = 15   // adoption order delivered
let xpDailyComplete    = 30   // all daily challenges done

// ── Level-up system ───────────────────────────────────────────

/// XP required to advance from `level` to `level + 1`.
func xpRequired(forLevel level: Int) -> Int { level * 150 }

/// Rewards the player receives when reaching a new level.
struct LevelUpReward {
    var newSpecies: AnimalSpecies? = nil
    var newProducerTier: ProducerLevel? = nil
    var bonusKibble: Int = 0
    /// A supply chain that unlocks at this level (Phase 2). The matching producer
    /// is derived from the chain ID and placed on the board automatically.
    var newSupplyProducer: ProducerLevel? = nil
    /// Card pack awarded at this level (nil = no pack).
    var cardPack: CardPackType? = nil

    var hasUnlock: Bool {
        newSpecies != nil || newProducerTier != nil || newSupplyProducer != nil
    }

    /// One-line summary for the level-up banner.
    func primaryMessage() -> String {
        if let s = newSpecies         { return "\(s.name)s join the sanctuary!" }
        if let p = newProducerTier    { return "\(p.displayName) now in shop!" }
        if let p = newSupplyProducer  { return "\(p.displayName) placed on your board!" }
        if let p = cardPack           { return "\(p.displayName) added to your collection!" }
        if bonusKibble > 0            { return "+\(bonusKibble) Kibble bonus!" }
        return "Keep rescuing!"
    }
}

/// Returns the reward a player receives upon reaching `level`.
func levelUpReward(for level: Int) -> LevelUpReward {
    var r = LevelUpReward()
    // Animal species are now unlocked by building map areas (family spawner system).
    // Rescue-tier producers (shelterPod/fosterHome) superseded by family spawners.
    // Supply producers unlock via level-up — placed on the board automatically.
    switch level {
    case 15: r.newSupplyProducer = .groomingBox
    case 20: r.newSupplyProducer = .feedBox
    case 25: r.newSupplyProducer = .shelterBox
    default: break
    }
    // Card packs at milestone levels
    switch level {
    case 3, 6:      r.cardPack = .star1
    case 9, 12:     r.cardPack = .star2
    case 15, 18:    r.cardPack = .star3
    case 20, 22:    r.cardPack = .star4
    case 25:        r.cardPack = .star5
    case 30:        r.cardPack = .star6
    default: break
    }
    return r
}

// ── Total Days track (specs/Spec_TotalDaysTrack.md) ──────────────
//
// A slower, forgiving counter under the 7-day login cycle: it counts days the
// player opened the game, never resets on a gap, and runs in repeating cycles.
// The thresholds (8 / 15 / 22 / 30) are measured from the reference; the
// rewards are PawSanctuary's own and unmeasured.

/// Length of one Total Days cycle, in days.
let loginTotalDaysCycle = 30

struct LoginMilestone {
    let day: Int
    let kibble: Int
    let dogTags: Int
    let cardPack: CardPackType?
}

let loginTotalDaysMilestones: [LoginMilestone] = [
    LoginMilestone(day: 8,  kibble: 40,  dogTags: 5,  cardPack: nil),
    LoginMilestone(day: 15, kibble: 60,  dogTags: 10, cardPack: .star1),
    LoginMilestone(day: 22, kibble: 80,  dogTags: 15, cardPack: nil),
    LoginMilestone(day: 30, kibble: 100, dogTags: 25, cardPack: .star2),
]

/// Where `totalDays` falls in the 30-day cycle, 1...30. Zero days (never
/// opened) reads as day 1 so the strip never shows "Day 0".
func loginCycleDay(forTotalDays totalDays: Int) -> Int {
    guard totalDays > 0 else { return 1 }
    return (totalDays - 1) % loginTotalDaysCycle + 1
}

/// The milestone `totalDays` lands exactly on, if any.
func loginMilestone(forTotalDays totalDays: Int) -> LoginMilestone? {
    guard totalDays > 0 else { return nil }
    let day = loginCycleDay(forTotalDays: totalDays)
    return loginTotalDaysMilestones.first { $0.day == day }
}

let loginDailyRewards: [(kibble: Int, dogTags: Int, label: String)] = [
    (kibble: 5,  dogTags: 0, label: "Day 1"),
    (kibble: 10, dogTags: 0, label: "Day 2"),
    (kibble: 5,  dogTags: 2, label: "Day 3"),
    (kibble: 15, dogTags: 0, label: "Day 4"),
    (kibble: 10, dogTags: 3, label: "Day 5"),
    (kibble: 20, dogTags: 0, label: "Day 6"),
    (kibble: 15, dogTags: 5, label: "Day 7"),
]

// MARK: - Held-item orders: tier caps (D14, Q21 option B)
//
// The highest 0-based tier an adoption order may ask for, per player-level band,
// read by `maxAchievableOrderTier(forPlayerLevel:)`. Under D14 an order consumes
// the items it asks for (D12 let one merge feed several orders and left the item
// on the board), so the D12 caps were too hard at the top. Option B from the D14
// economy model lowers two of them one step: levels 31 to 40 (9 to 8) and level
// 51 and up (11 to 10). Levels 1 to 30 and 41 to 50 are unchanged.
let orderMaxTierLevels31to40 = 8
let orderMaxTierLevel51Plus  = 10

// MARK: - Held-item orders: delivery (D14, tasks 1.4 and 1.5)
//
// How long a delivered item takes to leave its board cell (a short fade and
// shrink, no blur or shadow), and how small it gets on the way out. Under
// Reduce Motion the item only fades. The payout's own flight to the HUD is
// `RewardBurst`, unchanged.
let orderDepartureDuration: Double = 0.35
let orderDepartureEndScale: CGFloat = 0.2

// MARK: - Card album: set-reward ramp (specs/Spec_AlbumGrandPrize.md §5.1, Q1 a, Q6 a)
//
// What completing a card set pays, by COMPLETION ORDER, not by which set it is:
// the first set a player finishes pays rung 1, the sixth pays rung 6. Every set
// is equally hard (`drawCards` picks uniformly across all sets), so a ramp keyed
// to the set itself would pay the top rung to whichever set luck finished first.
// That is a recorded difference from the reference, which fixes the reward per
// set (D14). Kibble follows the reference's 100 to 500 energy ramp 1:1; Dog Tag
// and coin totals are unchanged from the old per-set rewards, with the coin
// order fixed so every currency rises. Kibble goes through `withPassBonus`.
//
// The rung index is `completedAlbumIDs.count` before the new set is appended, so
// no save field is needed. A count past the last rung pays the last rung.
struct AlbumSetReward: Equatable {
    let kibble: Int
    let dogTags: Int
    let coins: Int
}

let albumSetRewardRamp: [AlbumSetReward] = [
    AlbumSetReward(kibble: 100, dogTags: 5,  coins: 0),
    AlbumSetReward(kibble: 180, dogTags: 8,  coins: 500),
    AlbumSetReward(kibble: 260, dogTags: 10, coins: 750),
    AlbumSetReward(kibble: 340, dogTags: 12, coins: 1_000),
    AlbumSetReward(kibble: 420, dogTags: 15, coins: 1_500),
    AlbumSetReward(kibble: 500, dogTags: 25, coins: 2_500),
]

/// The reward for the set completed after `completedCount` others (0-based
/// rung). Clamped to the ramp, so an unexpected extra set pays the last rung.
func albumSetReward(forRung completedCount: Int) -> AlbumSetReward {
    guard let last = albumSetRewardRamp.indices.last else {
        return AlbumSetReward(kibble: 0, dogTags: 0, coins: 0)
    }
    return albumSetRewardRamp[min(max(0, completedCount), last)]
}

// MARK: - Album grand prize (Spec_AlbumGrandPrize.md §5.2, owner Q19 / Q2 a)
//
// Paid once per save when every card set is complete and the player claims it.
// Kibble goes through the Pass bonus like set kibble; coins through `earnCoins`.
// 100 Dog Tags is exactly one wildcard. Design proposals sized in the spec, not
// measured values.
let albumCollectionPrizeKibble  = 800
let albumCollectionPrizeDogTags = 100
let albumCollectionPrizeCoins   = 5_000

// MARK: - Rare cards bought with kibble (Spec_CardsAndChests.md §4.1, owner Q1-Q3, Q13)
//
// A missing rare can be bought outright; commons never can. Design proposals sized
// in the spec, not measured values. 50 is the reference's top-rarity price (5 star
// = 50 energy); 600 kibble for all 12 rares is 23% of the album's 2,600 kibble return.
let rareCardKibblePrice = 50

/// Missing rares offered at one time (owner Q3, 23 Nov 2026); the rest wait their turn.
let rareCardOffersPerDay = 3

// MARK: - Remote event file limits (Spec_RemoteEventData.md §5.1, task 7.2.2)
//
// Bounds a downloaded event file must stay inside (RemoteEventFile.swift). A
// file that breaks any of them is rejected whole (Q6). Kept here, not in the
// file, so a bad or hostile file cannot loosen them.

/// The event file revision this build's compiled calendar already includes. A
/// cached file is used only if its `revision` is higher (§5.2). 0 while no
/// file has been published; raise it when the compiled calendar takes in a
/// published file's changes.
let compiledCatalogRevision = 0

/// V1: largest accepted file, in bytes (256 KB).
let remoteEventFileMaxBytes = 262_144

/// V4: most milestones one track may have.
let remoteEventMaxMilestones = 20

/// V3: allowed duration of each event kind, in whole days (inclusive).
/// Kibble Drive is exactly 3 days (`KibbleDriveLifecycleTests`).
let remoteEventMilestoneTrackDays: ClosedRange<Int> = 1...7
let remoteEventPassDays: ClosedRange<Int> = 7...35
let remoteEventParallelBoardDays: ClosedRange<Int> = 1...7
let remoteEventKibbleDriveDays: ClosedRange<Int> = 3...3

/// V6: largest `amount` a single reward of each kind may carry, set at 2x the
/// largest single reward of that kind in the compiled event tracks (the
/// `ProgressTrackRegistry` tables of the calendar's events, not the Reward
/// Ladder or the Kibble Drive ladder, which stay code). Compiled maxima when
/// set: kibble 350, dogTags 20, cardPack 1.
///
/// coins, xp and boardItem appear in no compiled event track, so 2x the
/// compiled maximum is 0: V5 allows those kinds, but no file can use them
/// until a ceiling is chosen here on purpose. A kind missing from this table
/// has a ceiling of 0.
let remoteEventRewardAmountCeiling: [RewardKind: Int] = [
    .kibble: 700,
    .dogTags: 40,
    .cardPack: 2,
    .coins: 0,
    .xp: 0,
    .boardItem: 0,
]

/// V6: largest total `amount` of each reward kind across one track's free and
/// paid lanes together, set at 2x the largest compiled event track's total of
/// that kind (a Sanctuary Circle season: kibble 2,740, dogTags 136,
/// cardPack 1). Same zero rule as `remoteEventRewardAmountCeiling`.
let remoteEventTrackTotalCeiling: [RewardKind: Int] = [
    .kibble: 5_480,
    .dogTags: 272,
    .cardPack: 2,
    .coins: 0,
    .xp: 0,
    .boardItem: 0,
]

/// Days a started event's pin is kept after the event ends (Spec_RemoteEventData.md §5.5).
let eventPinRetentionDays = 7

// MARK: - Context tutorial (Spec_ContextTutorial.md §4.1, task 4.3)

/// Seconds a tutorial bubble waits after the previous one closes before the next
/// can show. Suggested start value; not from a reference, there to be tuned.
let tutorialMomentGapSeconds: Double = 20

// MARK: - Kibble Crate (cards and chests stage 3)

/// Charges in one Kibble Crate. 8 pieces × 15 kibble (tier 3) = 120 raw, the reference
/// offer's "~120"; merged fully they come to 126 (specs/Spec_CardsAndChests.md §4.2).
let kibbleCrateCharges = 8
/// Tier (0-based) of the kibble piece each tap places: `kibbleCurrencyValue(tier: 3)` = 15.
let kibbleCrateTier = 3

// MARK: - Energy pack crates (cards and chests stage 5)

/// One Kibble Crate's size: how many pieces it holds and the tier of each.
struct KibbleCrateSize: Equatable {
    let charges: Int
    let tier: Int
    /// Kibble if every piece is collected as it is (nothing merged).
    var kibbleValue: Int { charges * kibbleCurrencyValue(tier: tier) }
}

/// The kibble in each IAP energy pack arrives as Kibble Crates instead of a credit
/// (owner Q7, 23 Nov 2026). Owner, 25 Nov 2026: Small 100, Medium 300, Large 480 and
/// XL 1000 kibble; each crate is sized to that figure or at most 5% above it, never below.
///
///   Small  : 7 × tier 3 (15)        = 105
///   Medium : 5 × tier 5 (63)        = 315
///   Large  : 8 × tier 5 (63)        = 504
///   XL     : 2 crates of 8 × tier 5 = 1008
///
/// Tier-5 pieces are the top kibble tier and cannot be merged further.
func energyPackCrates(_ product: IAPProduct) -> [KibbleCrateSize] {
    switch product {
    case .energySmall:  return [KibbleCrateSize(charges: 7, tier: 3)]
    case .energyMedium: return [KibbleCrateSize(charges: 5, tier: 5)]
    case .energyLarge:  return [KibbleCrateSize(charges: 8, tier: 5)]
    case .energyXL:     return [KibbleCrateSize(charges: 8, tier: 5), KibbleCrateSize(charges: 8, tier: 5)]
    default:            return []
    }
}

// MARK: - Card trading (Q23)

/// Card trading ships switched off (owner Q23 (b), 28 Nov 2026): no trading UI, no Game
/// Center sign-in from the card album, no CloudKit call, no send, fetch or claim.
/// Before setting this to `true`: declare the data a trade stores (both players' Game
/// Center id and display name), lock down the `CardTrade` security roles and test with
/// two iCloud accounts (see the setup notes at the top of `CardTrading.swift`).
let cardTradingEnabled = false
