# Rewards

What winning a Shootout gives: party levels and loot (weapons, equipment, money, consumables), and how Rodeos modify loot. Game-design rules live in `Docs/Combat.md` ("Rewards").

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

> **Current implementation (Stats Phases 1–6):** Older “Current state” paragraphs below are historical pre-Phase-1 notes. Current Phase 1–6 behavior — including the current equipment/Rodeo loot composition — is recorded in [Stats and Modifiers](Stats%20and%20Modifiers.md) and the [Stats and Modifiers Implementation Plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md).

## Requirements (from `Docs/Combat.md`)

- **Levels**: the whole party shares a level; levels are gained on quest completion (level progression follows quest progression, not per-fight XP); levels increase character stats and Rodeo effectiveness and slightly increase Stagecoach speed.
- **Loot**: different enemies have different loot tables, keyed by the **enemy party** (decided — e.g. rats drop rat loot). Quest Shootouts are the exception: they either drop nothing or pay out only at the end of the quest (quest-side reward). Average loot scales with **quest progression** — the more main quests completed, the higher the average loot. Rodeos can increase or decrease loot; no uniques from Shootouts unless it's a quest.
- Possible drops: weapons and equipment (with affixes and rarity, see `Docs/Weapons and affixes.md`), money (not too much — quests are the main money source), comestibles and consumables (similar to town vendors).
- Vamoose (full party down) loses half of all loot (see [Death Injury and Retreat](Death%20Injury%20and%20Retreat.md)).

## Current state

**Implemented** (loot tables, generation and the handoff; authoring tables per enemy type is content work, and quest-end payouts stay with the quest system):

- `Party.gd` has `level` (read by the Rodeo manager for level scaling). Quest-completion leveling is an overworld/quest concern — the Shootout only reads the level.
- Loot tables in `Data/Shootout/LootTables/*.gd` (same `data` convention), keyed by enemy party (decided): `band` (quest-progression band: early/mid/late), `money {min, max, chance}`, `rolls`, and weighted `entries` of kind `consumable` (catalog `definitionId`; its `combatId` resolves the Data/Shootout/Items definition), `supply` (catalog `definitionId` plus an optional stack `amount`, default 1), `weapon`/`equipment` (handed to `ItemGeneration.generateItem` with a rarity pool) or `resources` (catalog `definitionId` plus material amount).
- `ItemGeneration.generateLoot(table, modifiers)` rolls money and entries and applies Rodeo loot modifiers plus party equipment `lootGold`/`lootItems` percentages — Rodeo flat amounts first, multipliers after; flat money applies even when the money roll misses. Backed by `rollWeightedEntry()`. Stackable entries resolve through `Data/Items/ItemCatalog.gd`; unknown or mismatched definitions are rejected rather than emitted as unnamed loot.
- Victory-only generation in `Shootout.generateLootForFight()`: skipped for losses, flights and quest fights (`encounterData.loot: false` for shootouts that pay at quest end — decided); the result lands in the `shootoutEnded` results payload as `loot` and is applied through `Party.applyLoot()` (money to the pouch, capacity-aware items to `inventory`). `applyFightResults()` returns the loot application as `lootResult`; the end screen shows accepted and overflow items, and `shootoutEnded` waits for its Continue/Leave overflow acknowledgment.
- Overflow is never silent: the scene-owned `Shootout/UI/ShootoutEndScreen.tscn` renders **Inventory full - left behind** rows from `lootResult.overflow` and its button reads **Leave overflow & continue** (plain **Continue** when nothing overflowed). Nothing applies, and no transition runs, until that acknowledgment. Deterministic acquisition order decides what fit; there is no loot-selection miniscreen yet (decided for the first iteration).
- Average loot scales with quest progression via `band` on the table: every authored table declares a band from `Data/Progression/ProgressionTable.gd` (the content lint rejects an unknown band), and quest encounter requests carry the projected band (`Quests.getProgressionBand()`) instead of a hardcoded value. Band-based *table selection* stays in the [Encounters](Encounters.md) pool once mid/late tables are authored; `generateLoot` itself stays band-agnostic.
- `RatAmbush` points at the `Bandits` table; `Shootout.lootTablesData` loads the folder. Event terminal choices can also use `{ "kind": "loot", "table": "res://Data/Shootout/LootTables/<Table>.gd" }`; the table is rolled once when the choice is made, and the same money/items stay held until the atomic Party event transaction at Continue (including weighted random-outcome branches). Direct event-loot item quantities likewise accept an inclusive `{ "min": 1, "max": 3 }` range and inline event `money` accepts a non-negative integer, `{ "min": 20, "max": 35 }` range, or an array of those ranges instead of a fixed amount.
- Tests: `Tests/TestLoot.gd` validates every table file, catalog definition/id references, resource quantities, rejection of unknown stackables, modifier composition, money ranges, weight distribution, rarity pools and empty-table behavior.

## Design

### Loot tables

Data-driven, same convention as the rest of `Data/Shootout`:

```gdscript
# Data/Shootout/LootTables/Bandits.gd
var data = {
	"name": "Bandits",
	"money": { "min": 2, "max": 6, "chance": 0.8 },
	"rolls": 1,                        # item rolls per fight
	"entries": [
		{ "kind": "consumable", "id": "Paregoric", "weight": 3 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 1 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 }
	]
}
```

- Loot tables are keyed by enemy party; the encounter metadata points at the enemy party's table (see [Encounters](Encounters.md)). Fights without a table drop money only. Quest Shootouts have no drops, or their loot is paid at quest completion by the quest system — not by `generateLoot()`.
- Average loot scales with main-quest progression: tables are authored per progression band (early/mid/late), and the encounter pool for a region picks the band matching completed main quests. Keep the band a data field on the table so scaling is authored, not coded.
- Weapon/equipment entries hand off to the existing item generator with the allowed rarities; consumables reference `Data/Shootout/Items` ids.

### Loot generation

New manager `Shootout/ShootoutLootManager.gd` (or a plain helper — the logic is small; proposed: helper on the shootout root to avoid another manager):

```gdscript
func generateLoot(encounterData, lootModifiers) -> Dictionary:
	# 1. roll money from the table; apply lootModifiers.amounts.money, then multipliers.money
	# 2. roll `rolls` entries by weight; resources amounts/multipliers apply to material-type drops
	# 3. returns { "money": int, "items": [itemInstance, ...] }
```

Called from `Shootout._on_battle_ended()` on player victory with `rodeoManager.consumeLootModifiers()`, replacing the current `print()`. The result travels with the `shootoutEnded` payload (extend the signal or emit a follow-up `lootGenerated(loot)` signal — proposed: extend `shootoutEnded(winningSide, results)` where `results` includes loot and surviving party state, consumed by the launcher, see [Encounters](Encounters.md)).

### Level scaling interaction

- Party level already scales Rodeo values via `applyLevelScaling()`; [Damage and Stats](Damage%20and%20Stats.md) stat derivation reads level-scaled bases from actor data when class/level stat growth lands (quest-side system, out of scope here).
- Loot tables can scale with party level later (e.g. rarity pools per level band) — keep `generateLoot()` reading level so this is a data change, not a code change.

## Files to create / modify

**Create**

- `Data/Shootout/LootTables/*.gd`.
- `Tests/TestLoot.gd`.

**Modify**

- `Globals/Shootout.gd` — load `Data/Shootout/LootTables` into `lootTablesData`.
- `Shootout/Shootout.gd` — `generateLoot()`, victory hook, extended `shootoutEnded` payload.
- Launcher code — add loot to the party inventory/money (`Globals/Party.gd`).

## Testing

`Tests/TestLoot.gd`:

- Loot table files validate: weights positive, referenced item ids exist, rarities known.
- Rodeo modifiers apply: Backpocket Check adds flat money; multipliers compose after flats.
- `consumeLootModifiers()` resets after consumption (already true — keep covered).
- Seeded RNG: money within min/max; entries respect weights over many rolls.
- Victory-only: a lost fight generates no loot (Vamoose halves carried loot instead).

## Implementation order

1. ✅ Loot table data format + loader + validation test.
2. ✅ `generateLoot()` + victory hook + `shootoutEnded` payload.
3. ✅ Party inventory/money handoff (`Party.applyLoot`).
4. Author tables per enemy type as encounters are authored (pending).

## Open Questions

1. ~~"Loot tables based on party name"~~ — **decided**: enemy party; quest Shootouts drop nothing or pay out at quest end; average loot scales with main-quest progression (progression-band tables).
2. ~~Where does the party inventory live?~~ — **decided**: `Globals/Party.gd` (`inventory` list + `money` pouch).
3. Should money scale with encounter difficulty (Dust-up vs Showdown) via the table or a global multiplier? (Separate from the quest-progression scaling above.)
4. Do bosses roll from unique tables with guaranteed drops (proposed: yes, quest loot handled by the quest, boss tables for the rest)?
