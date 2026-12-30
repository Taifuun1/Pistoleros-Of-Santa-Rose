# Cylinder Length and Pattern Fix Plan

**Status: design accepted; implementation pending.** This is the code-level correction for two related mismatches:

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

### D-01 — Legacy scalar compatibility

Previously generated/sold items can contain `stats.cylinderIncrease: <integer>`. Choose one explicit migration:

- Deterministic conversion (state exact conversion and weapon-position behavior), or
- Treat scalar legacy values as inactive/descriptive, keep item validity/pricing/sellability, and never infer a pattern.

Do not silently convert a scalar into repeated appended Chambers.

### D-02 — Authored affix pattern ranges

Choose exact prefix/suffix pattern pools and rarity handling:

- Prefixes `Deadeye's`, suffixes `of the High Roller`, `of the Dead Reckoning`.
- Exact pattern candidates per rarity.
- Whether rarity selects pattern strength, pattern identity, or both.
- Pattern lengths (2–6) and allowed numeric values (−3..3 recommended, unless a new rule is authored).
- How generated display/pricing maps a chosen pattern instead of the old scalar min/max.

### D-03 — Character/class extra indices

The design says entries outside weapon length are ignored. Decide whether that behavior is:

- Silent truncation, or
- Allowed data but reported as a content-lint warning/acceptance case for authored content that would never fire.

Truncation is a valid rule even if a warning is also added.

### D-04 — Pattern projection container

Choose one canonical field for computed patterns on actor stats:

- `stats.cylinderPatterns: Array[Array]` (recommended), or
- A dedicated equipment-pattern projection lane with a different explicit name.

Do not accumulate `cylinderIncrease` into a scalar `stats.cylinderIncrease` after the fix. Keep the authored affix key for save compatibility.

## 3. Current implementation mismatches

| Area | Current behavior | Target behavior |
|---|---|---|
| Base length | `max(weapon.size, class.size, character.size)` clamped 2–6 | `clamp(weaponMagazine.size(), 2, 6)` |
| Character/class overflow | Contributes through the longest source | Ignored outside weapon length |
| `cylinderIncrease` | Integer 0–3 appended copies of the last numeric Chamber | Pattern array added to matching positions |
| Ordering | Ordinary modifier applied before appended Chambers | Pattern contributions form base; ordinary modifier applies afterward |
| UI | `+N Cylinder increase` | Pattern-aware contribution and comparison |
| Save/content | Scalar integer accepted | Pattern schema plus explicit D-01 legacy policy |

Relevant code today:

- `Shootout/ShootoutCylinderManager.gd:51–83` records `extraChambers`.
- `ShootoutCylinderManager.gd:164–179` appends repeated last numeric Chambers.
- `ShootoutCylinderManager.gd:187–218` builds length from the longest source Magazine.
- `Globals/ItemGeneration.gd` rolls a numeric affix range.
- `Globals/CharacterStatCalculator.gd` projects a flat equipment stat.
- `Data/Items/AffixData.gd` authors numeric min/max and flat display metadata.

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

- [ ] Fill D-01–D-04 above.
- [ ] Add failing characterization for current weapon/class/character lengths and old affix shape, marked as old behavior.
- [ ] Write exact examples for:
  - Weapon 3 + class 4 + character 4 → length 3.
  - Weapon 6 + shorter sources → length 6.
  - Short and long `cylinderIncrease` patterns → overlap only, no extension.
  - Special Chamber collisions and all-Hit fallback.
- [ ] Inspect production saves/generated item snapshots for scalar `cylinderIncrease`; record the chosen D-01 migration case.
- [ ] Update `Docs/Combat.md`, `Docs/System Design/Shootout/Cylinders.md`, and `Docs/System Design/Content and Balance Catalog.md` to the final chosen schema.

### Phase 1 — Weapon-authoritative Cylinder build

Production:

- [ ] Refactor `Shootout/ShootoutCylinderManager.gd:51–83` to collect Cylinder patterns (using the D-04 field) and remove `extraChambers` storage.
- [ ] Replace `rebuild()` and `buildCylinder()` with weapon-authoritative length construction from §4.
- [ ] Preserve existing source/special/ordinary-modifier contracts and API compatibility for existing consumers.
- [ ] Preserve the optional modifier signature or migrate all call sites deliberately; do not let old positional calls pass a modifier into a new pattern parameter silently.
- [ ] Remove `MAX_EQUIPMENT_CHAMBERS` and all last-value repetition.
- [ ] Preserve `currentChamber`, `advance`, `getHitQuality`, `applyCylinderModifier`, and `clearCylinderModifier` behavior except for the corrected base.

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

- [ ] Update `Tests/TestCylinders.gd` for all length cases, overlap, fallback, special priority, replacement, and clamp cases.
- [ ] Prove a weapon-3 + class-4 + character-4 Cylinder truncates index 3.
- [ ] Prove weapon-6 Cylinders can still include source entries up to index 5.
- [ ] Prove no source path can append after construction.

### Phase 2 — Affix schema, generation, and projection

Production:

- [ ] Change `Data/Items/AffixData.gd` `cylinderIncrease` values from `{min,max}` integers to the chosen D-02 pattern choices/ranges.
- [ ] Change `Globals/ItemGeneration.gd` to select/copy the pattern deterministically, without consuming randomness merely for display or Journal projection.
- [ ] Change `Globals/CombatStatRegistry.gd` to describe pattern consumer support and reject the old flat scalar form in new generation/vendor stock.
- [ ] Change `Globals/CharacterStatCalculator.gd` to collect patterns into `stats.cylinderPatterns` (or the D-04 lane) instead of adding a scalar stat.
- [ ] Update Party/direct-enemy projection so `ShootoutCylinderManager` receives that same canonical pattern list; equipment generation and starter projection must use the same source.
- [ ] Update Journal Inventory comparison and item details to show a readable pattern or Cylinder contribution, not the misleading flat `+N` number.
- [ ] Update vendor pricing to use the selected pattern's authored pricing, not the retired scalar range.

Tests:

- [ ] `Tests/TestItemGeneration.gd`: pattern identity, valid values, deterministic repeat, rarity selection, no extra length.
- [ ] `Tests/TestEquipmentStats.gd`: equipment pattern projection, preview/commit parity, no mutation of Party-owned arrays.
- [ ] `Tests/TestInventoryTab.gd`: readable pattern and no flat-stat comparison artifact.
- [ ] `Tests/TestVendors.gd`: fixed/rolled vendor stock can still purchase generated pattern items atomically.

### Phase 3 — Legacy import, save/reset, and validation

Production:

- [ ] Implement D-01 in `Party`/`InventoryRules` import and `SaveGame` validation. Never silently roll a new pattern on import.
- [ ] Update `Docs/System Design/Journal/Inventory and Equipment.md` example schema and any affix-type contract text.
- [ ] Add `TestContentLint` validators for pattern arrays, values, types, lengths, ids and production schema, including deliberate broken fixtures.
- [ ] Validate weapon Magazine 2–6 and decide/report character/class extra-index behavior per D-03.
- [ ] Keep Cylinder state reconstruction deterministic on fight start and save/Continue; no save-owned Cylinder duplicate is required.
- [ ] Reset all projection-only pattern state on New Game.

Tests:

- [ ] `Tests/TestSaveGame.gd`: current pattern import, legacy scalar policy, atomic rejection of invalid pattern payloads.
- [ ] `Tests/TestNewGameReset.gd`: canonical defaults and no lingering projected patterns.
- [ ] `Tests/TestContentLint.gd`: scalar pattern rejected for new content, invalid type/value rejected, valid patterns accepted.
- [ ] `Tests/TestInventory.gd`: old/new item validity and pricing policy.

### Phase 4 — Combat, regression, and documentation closure

- [ ] Verify combat previews and actual actions use identical corrected Chambers (no extra randomness or mutation from preview).
- [ ] Verify Cigarette decisions still resolve against the weapon-defined final length; there are no equipment-appended Chambers.
- [ ] Review encounter metrics for the removed fourth-slot contribution and new affix patterns. Do not re-record simply to obtain green tests; use D-16 balance review for any accepted changes.
- [ ] Run focused suites:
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
- [ ] Run combat/progression and the complete unfiltered `RunAll` with adequate timeout.
- [ ] Update [Stats and Modifiers](../Shootout/Stats%20and%20Modifiers.md), [Cylinders](../Shootout/Cylinders.md), [Supply Feature](../../Supply%20Feature.md), [Weapons and affixes](../../Weapons%20and%20affixes.md), and [Testing](../Testing.md) from “pending correction” to implemented only after all checks pass.

## 6. Acceptance gate

The fix is complete only when all are true:

- [ ] Weapon Magazine alone determines length for every registered actor.
- [ ] Character/class entries outside weapon length never appear in the Cylinder.
- [ ] `cylinderIncrease` is a pattern, added to existing positions and never appending.
- [ ] Multiple pattern sources sum and clamp 0–3 correctly.
- [ ] Reload/Jammed/special Chambers and priority remain unchanged.
- [ ] Ordinary Cylinder modifier replacement still works.
- [ ] Item generation, Journal comparison, vendor pricing and inventory presentation understand pattern affixes.
- [ ] Save/Continue/New Game behavior matches D-01/D-04 and does not reroll patterns.
- [ ] Content lint rejects malformed new schema while preserving explicit legacy policy.
- [ ] Combat previews and real resolution agree.
- [ ] All focused suites pass and full unfiltered `RunAll` passes on the final revision.
- [ ] Stats/Supply/Cylinder design documents and Testing are updated in the same change.

## 7. Out of scope

- Adding Cigarettes or other Supply content.
- Changing ordinary in-fight Cylinder modifier semantics beyond preserving replace behavior.
- Changing quality floors, attack scaling, weapon damage, or turn order.
- Rebalancing every weapon class unless the corrected length/pattern behavior requires a D-16 follow-up.
