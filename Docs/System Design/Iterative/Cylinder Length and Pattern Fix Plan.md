# Cylinder Length and Pattern Fix Plan

**Status: implemented (2026-12-30).** This is the code-level correction for two related mismatches, both now fixed and verified by the focused suites and full `RunAll`:

1. `ShootoutCylinderManager.buildCylinder()` currently uses the longest of weapon/class/character Magazines instead of the weapon Magazine's length.
2. `cylinderIncrease` is currently a flat integer that appends copies of the last numeric Chamber instead of contributing a Cylinder pattern.

This plan corrects both without reworking the rest of the Cylinder, attack, or buff systems. It is an independent follow-up to [Stats and Modifiers](../Shootout/Stats%20and%20Modifiers.md), not a replacement for the completed Stats Phases 0–6.

## 1. Resolved design

### Weapon length is authoritative

- An equipped weapon's Magazine determines final Cylinder length.
- Valid weapon Magazine length is **2–6**.
- A character/class Magazine can be shorter or longer than the weapon Magazine, but only indices inside the weapon Magazine length contribute.
- Character/class entries beyond the weapon length do not extend the Cylinder.
- If no usable weapon Magazine exists, preserve the existing `[2, 2, 2, 2]` all-Hit fallback (length 4).

### `cylinderIncrease` is a Cylinder pattern

- `cylinderIncrease` supplies a Cylinder pattern, not a count of extra Chambers and not an integer scalar.
- Every overlapping pattern index contributes its Chamber value to the Cylinder.
- Pattern values are summed with weapon, character, class and other eligible pattern sources, then clamped.
- A pattern does **not** append Chambers or change Cylinder length.
- Patterns shorter than the weapon Cylinder contribute only the positions they author.
- Longer pattern entries beyond the weapon length do not extend the Cylinder.
- Pattern values are numeric only. Reload/Jammed/special Chambers cannot be introduced or replaced by `cylinderIncrease`.

### Existing Cylinder contracts stay intact

- Special-Chamber priority remains **weapon > class > character**.
- Ordinary in-fight Cylinder modifiers keep their current replace semantics and are applied after base pattern construction.
- Numeric Chambers clamp to 0–3.
- Quality floors are applied at the hit-quality read and do not rewrite stored Cylinder patterns.
- Weapon attacks/attack abilities advance the Cylinder; Items, Ducks and repositioning do not.

## 2. Decisions still to fill before implementation

### D-01 — Legacy scalar compatibility (resolved)

**Treat scalar legacy values as inactive/descriptive, keep item validity/pricing/sellability, and never infer a pattern.** No conversion is performed: pre-existing `stats.cylinderIncrease: <integer>` and legacy scalar affix `value` fields remain accepted by save/Party import and by VendorPricing (old flat-point fallback) but contribute no Cylinder pattern and never append Chambers. Item display renders `Cylinder pattern (Legacy value - inactive)`. New generation always writes canonical pattern arrays; `CombatStatRegistry.isAffixValueValidForNewGear()` and `VendorStockGenerator` reject scalar pattern affixes in new vendor stock.

### D-02 — Authored affix pattern ranges (resolved)

**Prefixes and suffixes share one `cylinderIncrease` pool:** Prefix `Deadeye's`, suffix `of the High Roller`, suffix `of the Dead Reckoning`. Rarity selects **both pattern identity and strength** (higher rarity unlocks longer/stronger patterns); all patterns have length 2–6 and integer values −3..3. Candidate choices and authored vendor prices live in `Data/Items/AffixData.gd` `CYLINDER_PATTERN_CHOICES`:

| Rarity | Candidates `{pattern, price}` |
|---|---|
| Common | `{[1, 0], 4}`, `{[0, 1], 4}`, `{[1, -1], 3}`, `{[-1, 1], 3}` |
| Uncommon | `{[1, 0, 1], 9}`, `{[0, 1, 0], 6}`, `{[1, -1, 1], 7}`, `{[-1, 1, 0], 5}` |
| Rare | `{[1, 1, -1, 1], 14}`, `{[2, 0, -1, 0], 12}`, `{[0, 2, -1, 1], 12}`, `{[1, -1, 1, 0], 10}` |
| Epic | `{[2, 0, 1, 0, 1, -1], 20}`, `{[1, 2, -1, 1, 0, 1], 19}`, `{[2, -1, 1, 1, 0], 17}`, `{[0, 2, 1, -1, 2], 17}` |

`ItemGeneration` rolls one candidate index, returns a copied pattern and stores it under item `stats.cylinderIncrease` (single pattern array, or a pattern list when both affixes roll the stat). Vendor pricing maps the chosen pattern to its authored price through `AffixData.patternPrice()` rather than the retired scalar min/max range. Category: offense; values/prices are initial placeholders.

### D-03 — Character/class extra indices (resolved)

**Silent truncation at runtime.** `ShootoutCylinderManager.buildCylinder()` iterates only `0 .. clamp(weaponMagazine.size(), 2, 6) - 1`; character/class entries beyond that are ignored (and cannot extend the Cylinder). No content-lint warning is required because character/class Magazines are authored independently of the eventually equipped weapon; the existing lint still validates each authored weapon Magazine length 2–6. Tests prove weapon 3 + class 4 + character 4 truncates index 3 and weapon 6 admits indices up to 5.

### D-04 — Pattern projection container (resolved)

**Canonical actor field: `stats.cylinderPatterns: Array[Array]`.** `CharacterStatCalculator` collects equipped-item `stats.cylinderIncrease` patterns (via `Globals/CylinderPatterns.gd`) into duplicated pattern arrays on `stats.cylinderPatterns`; it erases any scalar `stats.cylinderIncrease` from projected stats and never accumulates that scalar. Item payloads keep the authored `stats.cylinderIncrease` key for save compatibility; direct actors can author `stats.cylinderPatterns`. `ShootoutCylinderManager.registerActor()` reads only that canonical field. Journal comparison compares the pattern lists instead of a flat `+N` stat, and `ItemStats` renders readable patterns. On New Game no projected pattern state lingers because member base stats are never mutated.

## 3. Current implementation mismatches

| Area | Current behavior | Target behavior |
|---|---|---|
| Base length | `max(weapon.size, class.size, character.size)` clamped 2–6 | `clamp(weaponMagazine.size(), 2, 6)` |
| Character/class overflow | Contributes through the longest source | Ignored outside weapon length |
| `cylinderIncrease` | Integer 0–3 appended copies of the last numeric Chamber | Pattern array added to matching positions |
| Ordering | Ordinary modifier applied before appended Chambers | Pattern contributions form base; ordinary modifier applies afterward |
| UI | `+N Cylinder increase` | Pattern-aware contribution and comparison |
| Save/content | Scalar integer accepted | Pattern schema plus explicit D-01 legacy policy |

Relevant code today (historical mismatch snapshot; corrected by this plan):

- `Shootout/ShootoutCylinderManager.gd` records pattern sources from `actor.stats.cylinderPatterns` and rebuilds per §4.
- `Globals/CylinderPatterns.gd` owns canonical pattern validation, normalization, formatting, item-stat appending and payload checks.
- `Globals/ItemGeneration.gd` selects and copies authored pattern candidates.
- `Globals/CharacterStatCalculator.gd` projects patterns into `stats.cylinderPatterns` (no scalar lane).
- `Data/Items/AffixData.gd` authors per-rarity pattern choices/prices.

## 4. Target runtime contract

```text
buildBaseCylinder(weapon, class, character, patternSources):
    if weapon has no usable Magazine:
        return [2, 2, 2, 2]

    length = clamp(weapon.size(), 2, 6)
    for i in 0 .. length-1:
        numeric =
            weapon[i]
          + class[i] if present
          + character[i] if present
          + sum(patternSources[*][i] if present)

        special =
            weapon special, else class special, else character special

        cylinder[i] = special if present else clamp(numeric, 0, 3)

    return cylinder

applyOrdinaryModifier(baseCylinder, modifier):
    return the current selected-index amount modification/clamp

hitQuality(cylinder, chamberIndex, floors):
    return max(cylinder[chamberIndex], floors)
```

No code path may append a Chamber or synthesize a last-value repeat.

## 5. Iterative implementation phases

### Phase 0 — Contract and characterization

- [x] Fill D-01–D-04 above.
- [x] Add failing characterization for current weapon/class/character lengths and old affix shape, marked as old behavior.
- [x] Write exact examples for:
  - Weapon 3 + class 4 + character 4 → length 3.
  - Weapon 6 + shorter sources → length 6.
  - Short and long `cylinderIncrease` patterns → overlap only, no extension.
  - Special Chamber collisions and all-Hit fallback.
- [x] Inspect production saves/generated item snapshots for scalar `cylinderIncrease`; record the chosen D-01 migration case.
- [x] Update `Docs/Combat.md`, `Docs/System Design/Shootout/Cylinders.md`, and `Docs/System Design/Content and Balance Catalog.md` to the final chosen schema.

### Phase 1 — Weapon-authoritative Cylinder build

Production:

- [x] Refactor `Shootout/ShootoutCylinderManager.gd:51–83` to collect Cylinder patterns (using the D-04 field) and remove `extraChambers` storage.
- [x] Replace `rebuild()` and `buildCylinder()` with weapon-authoritative length construction from §4.
- [x] Preserve existing source/special/ordinary-modifier contracts and API compatibility for existing consumers.
- [x] Preserve the optional modifier signature or migrate all call sites deliberately; do not let old positional calls pass a modifier into a new pattern parameter silently.
- [x] Remove `MAX_EQUIPMENT_CHAMBERS` and all last-value repetition.
- [x] Preserve `currentChamber`, `advance`, `getHitQuality`, `applyCylinderModifier`, and `clearCylinderModifier` behavior except for the corrected base.

Suggested signature (optional modifier last to avoid confusion):

```gdscript
static func buildCylinder(
    weaponMagazine: Array,
    classMagazine: Array,
    characterMagazine: Array,
    patternSources: Array = [],
    modifier = null
) -> Array:
```

Tests:

- [x] Update `Tests/TestCylinders.gd` for all length cases, overlap, fallback, special priority, replacement, and clamp cases.
- [x] Prove a weapon-3 + class-4 + character-4 Cylinder truncates index 3.
- [x] Prove weapon-6 Cylinders can still include source entries up to index 5.
- [x] Prove no source path can append after construction.

### Phase 2 — Affix schema, generation, and projection

Production:

- [x] Change `Data/Items/AffixData.gd` `cylinderIncrease` values from `{min,max}` integers to the chosen D-02 pattern choices/ranges.
- [x] Change `Globals/ItemGeneration.gd` to select/copy the pattern deterministically, without consuming randomness merely for display or Journal projection.
- [x] Change `Globals/CombatStatRegistry.gd` to describe pattern consumer support and reject the old flat scalar form in new generation/vendor stock.
- [x] Change `Globals/CharacterStatCalculator.gd` to collect patterns into `stats.cylinderPatterns` (or the D-04 lane) instead of adding a scalar stat.
- [x] Update Party/direct-enemy projection so `ShootoutCylinderManager` receives that same canonical pattern list; equipment generation and starter projection must use the same source.
- [x] Update Journal Inventory comparison and item details to show a readable pattern or Cylinder contribution, not the misleading flat `+N` number.
- [x] Update vendor pricing to use the selected pattern's authored pricing, not the retired scalar range.

Tests:

- [x] `Tests/TestItemGeneration.gd`: pattern identity, valid values, deterministic repeat, rarity selection, no extra length.
- [x] `Tests/TestEquipmentStats.gd`: equipment pattern projection, preview/commit parity, no mutation of Party-owned arrays.
- [x] `Tests/TestInventoryTab.gd`: readable pattern and no flat-stat comparison artifact.
- [x] `Tests/TestVendors.gd`: fixed/rolled vendor stock can still purchase generated pattern items atomically.

### Phase 3 — Legacy import, save/reset, and validation

Production:

- [x] Implement D-01 in `Party`/`InventoryRules` import and `SaveGame` validation. Never silently roll a new pattern on import.
- [x] Update `Docs/System Design/Journal/Inventory and Equipment.md` example schema and any affix-type contract text.
- [x] Add `TestContentLint` validators for pattern arrays, values, types, lengths, ids and production schema, including deliberate broken fixtures.
- [x] Validate weapon Magazine 2–6 and decide/report character/class extra-index behavior per D-03.
- [x] Keep Cylinder state reconstruction deterministic on fight start and save/Continue; no save-owned Cylinder duplicate is required.
- [x] Reset all projection-only pattern state on New Game.

Tests:

- [x] `Tests/TestSaveGame.gd`: current pattern import, legacy scalar policy, atomic rejection of invalid pattern payloads.
- [x] `Tests/TestNewGameReset.gd`: canonical defaults and no lingering projected patterns.
- [x] `Tests/TestContentLint.gd`: scalar pattern rejected for new content, invalid type/value rejected, valid patterns accepted.
- [x] `Tests/TestInventory.gd`: old/new item validity and pricing policy.

### Phase 4 — Combat, regression, and documentation closure

- [x] Verify combat previews and actual actions use identical corrected Chambers (no extra randomness or mutation from preview).
- [x] Verify Cigarette decisions still resolve against the weapon-defined final length; there are no equipment-appended Chambers.
- [x] Review encounter metrics for the removed fourth-slot contribution and new affix patterns. Do not re-record simply to obtain green tests; use D-16 balance review for any accepted changes.
- [x] Run focused suites:
  - `TestCylinders`
  - `TestEquipmentStats`
  - `TestItemGeneration`
  - `TestInventoryTab`
  - `TestSaveGame`
  - `TestContentLint`
  - `TestEffects`
  - `TestDamage`
  - `TestTargeting`
  - `TestEnemyAI`
- [x] Run combat/progression and the complete unfiltered `RunAll` with adequate timeout.
- [x] Update [Stats and Modifiers](../Shootout/Stats%20and%20Modifiers.md), [Cylinders](../Shootout/Cylinders.md), [Supply Feature](../../Supply%20Feature.md), [Weapons and affixes](../../Weapons%20and%20affixes.md), and [Testing](../Testing.md) from “pending correction” to implemented only after all checks pass.

## 6. Acceptance gate

The fix is complete only when all are true:

- [x] Weapon Magazine alone determines length for every registered actor.
- [x] Character/class entries outside weapon length never appear in the Cylinder.
- [x] `cylinderIncrease` is a pattern, added to existing positions and never appending.
- [x] Multiple pattern sources sum and clamp 0–3 correctly.
- [x] Reload/Jammed/special Chambers and priority remain unchanged.
- [x] Ordinary Cylinder modifier replacement still works.
- [x] Item generation, Journal comparison, vendor pricing and inventory presentation understand pattern affixes.
- [x] Save/Continue/New Game behavior matches D-01/D-04 and does not reroll patterns.
- [x] Content lint rejects malformed new schema while preserving explicit legacy policy.
- [x] Combat previews and real resolution agree.
- [x] All focused suites pass and full unfiltered `RunAll` passes on the final revision.
- [x] Stats/Supply/Cylinder design documents and Testing are updated in the same change.

## 7. Out of scope

- Adding Cigarettes or other Supply content.
- Changing ordinary in-fight Cylinder modifier semantics beyond preserving replace behavior.
- Changing quality floors, attack scaling, weapon damage, or turn order.
- Rebalancing every weapon class unless the corrected length/pattern behavior requires a D-16 follow-up.
