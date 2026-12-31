
# Weapons, equipment and affixes

Names for weapons, equipment and affixes. Rollable affix stats. Rarity tiers for weapons and equipment.

Affixes are rolled with item type, rarity, and zone as parameters. Type will set wich type of item the rolled item will be(Revolver, Johnny B. etc.). Rarity is decided by the level of the party, which is tied to main quest progression — rolled items always use the party's current main quest rarity; a specific rarity can also be passed as a parameter when generating an item directly. Rarity is the item's power tier — items have no separate tier stat. The current zone for the party sets the zone. Each type of equipment has restrictions on which affixes it can roll(defined loosely in [Combat doc](Combat.md)). Affixes are tied to specific stats. Every rolled item always gets two affixes regardless of rarity; each affix is chosen based on a random stat line. Unique modifiers and flavour texts are reserved for unique items. The UI node for an item is in [Item Stat node](../Nodes/Item%20Stats/ItemStats.tscn).

**Affix support (commit 12):** the rollable pool is governed by `Globals/CombatStatRegistry.gd` `AFFIX_DECISIONS`. Sundance (turn order), Grizzled (MxEN), Prospector's/of the Mother Lode (loot gems), of the Cattleherder (lasso damage), Whiskey-Soaked (liquid skull duration), Rattlesnake's/Firebrand (poison/bleed affliction) and of the Poker Face (negative-effect duration reduction) no longer roll or sell: turn order duplicates the initiative contract, MxEN/lasso/gems have no systems yet, and the affliction/duration rules are undocumented. Previously rolled items carrying these stats keep their text, pricing and save validity. The design names stay below as the reserved backlog for when those systems arrive.

**Weapon base stats (Phase C item 3, 2026-12-21):** each weapon base in `Data/Items/WeaponData.gd` authors its own combat stats: a `baseStats` roll range (currently `damage`), a Cylinder `magazine` and position `ranges`. **Cylinder correction (implemented):** the equipped weapon `magazine` determines final Cylinder length (2–6); character/class entries beyond that length are silently truncated (D-03). Generated weapons roll their base stats from that base's authored ranges in `Globals/ItemGeneration.gd` (with `RARITY_STAT_BONUS` per rarity); the two rolled affixes keep using the per-rarity `AffixData` ranges below. Actor weapons and starter gear carry the weapon base id (`definitionId`) so combat reads that weapon's own Magazine/ranges, with family fallbacks for legacy/synthetic ids. Starter weapons use ordinary base pricing and are sellable after a replacement returns them to carried inventory; equipped weapons cannot be sold, dropped or Bank-deposited, and Party/save import rejects a missing or null weapon so every member always has a usable fight weapon.

**Cylinder pattern affix (implemented, D-01/D-02/D-04):** `cylinderIncrease` is a `pattern`-kind stat in `AffixData.gd`. Each rarity authors exact pattern candidates `{ "pattern": [ints −3..3, length 2–6], "price": positive int }`; rarity selects both pattern identity and strength. Deadeye’s, of the High Roller and of the Dead Reckoning share this pool:

| Rarity | Pattern candidates (authored price) |
|---|---|
| Common | `[1, 0]` (4), `[0, 1]` (4), `[1, -1]` (3), `[-1, 1]` (3) |
| Uncommon | `[1, 0, 1]` (9), `[0, 1, 0]` (6), `[1, -1, 1]` (7), `[-1, 1, 0]` (5) |
| Rare | `[1, 1, -1, 1]` (14), `[2, 0, -1, 0]` (12), `[0, 2, -1, 1]` (12), `[1, -1, 1, 0]` (10) |
| Epic | `[2, 0, 1, 0, 1, -1]` (20), `[1, 2, -1, 1, 0, 1]` (19), `[2, -1, 1, 1, 0]` (17), `[0, 2, 1, -1, 2]` (17) |

Generated affixes copy the chosen pattern (one deterministic RNG index, no extra roll for display/projection). Item stats keep the authored `cylinderIncrease` key; a single pattern is stored as `[1, 0, 1]`, and an item that rolls the stat on both affixes stores a list of patterns `[[...], [...]]` so each stays within −3..3. `CharacterStatCalculator` collects these into the canonical `stats.cylinderPatterns: Array[Array]` projection (never a scalar `stats.cylinderIncrease`); `ShootoutCylinderManager` adds overlapping indices without changing length. Vendor pricing uses each candidate’s authored price. **Legacy scalar policy (D-01):** previously generated/sold items with `stats.cylinderIncrease: <integer>` (or a scalar affix value) remain valid, importable, sellable and priceable via the flat-point fallback, but the scalar is descriptive/inactive and never infers or appends a pattern. `TestContentLint` rejects malformed pattern pools/values/lengths/types and scalar authors in new content, while `TestSaveGame` proves atomic rejection of malformed pattern payloads and preservation of legacy scalars.

## Rarity (Common → Unique)

- **Trail-Worn** (common)
- **Serviceable** (uncommon)
- **Well-Kept** (rare)
- **Storied** (epic)
- **Legendary of the West** (unique tier — one-of-a-kind named items, no random affixes, they have their own lore, unique modifiers and fixed stats)

## Affix stats

Affix stat values are rolled per rarity. Flag stats (Silence immunity) grant their effect instead of rolling a numeric value.

Revolver damage
Rifle damage
Shotgun damage
Gunpowder stick damage
Liquid skull damage
Liquid skull duration
Shrapnel boom damage
Lasso damage increase
Damage against marked
Cylinder increase
High Tailin'
Six Shootin'
Taffyin'
MxHp
MxEn
Style increase
Sand increase
Initiative increase
Turn order increase
Reduce negative effect potency
Reduce negative effect duration
Damage piercing
Damage taken reduction
Damage taken reduction when taunting
Mxhp healed when taunting per turn
Silence immunity
Increased loot (gold)
Increased loot (items)
Increased loot (gems)
Poison affliction
Bleed affliction

## Prefixes

### Offense

Deadeye's — Cylinder increase
Gunslinger's — Revolver damage
Smokewagon — Shotgun damage
Bloodied — Damage versus marked
Sharpshot — Rifle damage
Widowmaker's — Damage piercing

### Defense

Ironclad — Sand
Ace-high - Style
Stonewall — Mxhp healed when taunting per turn
Rawhide-Tough — MxHP
Undertaker's — Damage taken reduction
Grizzled — MxEN
Bronco - Reduce negative effect potency

### Utility/Speed

Cowboys - Six Shootin'
Fleet-Footed — High Tailin'
Coyote's — Initiative
Sundance — Turn order
Prospector's — Increased loot (gems)
Silver-Tongued — Taffyin'
Stagecoach's - Increased loot (items)

### Status

Rattlesnake's — Poison affliction
Firebrand — Bleed affliction
Thunderhead's — Gunpowder stick damage
Saloon-Forged - Liquid skull damage
Whiskey-Soaked - Liquid skull duration
Dusty - Silence immunity

## Suffixes
...of the Long Rider - Initiative increase
...of the Tinkerers - Damage piercing
...of the Quickdraw — High tailin'
...of the Hangman - Bonus vs. marked
...of the Urie Prairie Wolf - Damage versus marked
...of the Iron Horse - Damage reduction
...of the Lonesome Trail - Rifle damage
...of the High Roller - Cylinder increase
...of the Snake Charmer - Poison potency reduction
...of the Last Stand - Damage taken reduction when taunting
...of the Six Feet Under - Shrapnel boom damage
...of the Gold Rush - Increased loot (gold)
...of the Dead Reckoning - Cylinder increase
...of the Cattleherder - Lasso damage increase
...of the Poker Face - Reduce negative effect duration
...of the Mother Lode - Increased loot (gems)
...of the Lucky Horseshoe - Increased loot (items)

Example rolled item: "Well-kept Deadeye's Six-Shooter of the Quickdraw"

## Weapons

### Revolvers

44\. Magnum
500\. Bushwhacker
Cattleman
Colt 1851 Navy
Colt Paterson
Colt Python
Colt Walker
LeMat
Pepper-box
Remington 1875
Remington Army
Bisley
Colt Single Action Army
Smith & Wesson
Taurus

### Rifles

Hawken
Remington Rolling Block
Repeating Carbine
Sharps 1853
Sharps 1874
Winchester 37
Winchester 69
Winchester Henry
Winchester Hotchkiss
Winchester Wild West
Winchester Under Barrel
Winchester Trapper

### Shotguns

A.H. Fox Double Barrel
Colt 1839
Colt 1855 Revolving
Ithaca 12 Gauge
Ithaca Double Barrel
L.C. Smith Hammerless
Winchester 1887
Winchester 1893
Winchester 1897
W.W. Greener

## Zone-Tied Items

Zone-tiered item names are purely flavour, they have no impact on the equipments stats or look. They are either tied to only dropping in their respective zones or anywhere.

### Cassidy Hills

Prospector's Britches
Silver Vein Belt
Coal-Dusted Stetson

### Oakley Peak

Angora Winter Chaps
Frostbit Duster
Snowshoe Trail Boots
Ice-Crusted Bandolier

### Urie Prairie

Urie Prairie Rider's Duster
Green Hollow Bandana
Meadowlark Boots
Sandstorm Veil
Sun-Bleached Stetson
Dust Devil's Duster
Cracked-Leather Boots

### Kipley Wilds

Woodsman's Flannel Coat
Needle-Stitched Boots

### Swamp

Mudder's Work Boots
Gator-Hide Belt
Swamp Rat's Poncho
Mossy Bandolier

### Wild West

Echo Walker's Boots
Red Rock Duster
Canyon Wind Bandana
Undertaker's Black Coat
Hangman's Neckerchief
Phantom Rider's Spurs
Six Feet Under Belt

### Town

Gambler's Waistcoat
Saloon-Keeper's Vest
Preacher's Frock Coat
Marshal's Badge Belt

## Unique/Legendary Items
"Widowmaker" — six-shooter
"Big Iron" — six-shooter
"High Noon" - six-shooter
"Lawgivers Justice" - rifle
"Winchester Rotating Rifle" - rifle
"Buckshot" - shotgun
"Buffalo Tamer" - shotgun
"Coyote's Last Howl" — bandana
"The Gambler's Deck" — belt
"Miner's Toolrack" - belt
"The Undertaker's Coat" — duster
"Pine Hill Spurs" — boots
"Stylish Spurs" - boots
