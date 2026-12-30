# Damage and Stats

The stat model and the hit/damage calculation pipeline: offensive and defensive damage types, weapon family rules, resistances and final modifiers. Game-design rules live in `Docs/Combat.md` ("Stats", "Damage and hit calculation", "Weapons").

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

## Resolved target decisions (Phases 1–6 implemented)

The D-01–D-16 answers in the [Stats and Modifiers implementation plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md) supersede older contradictions below. **Phases 1–6 implement core derivation/class/Journal, attack-Move weapon scaling, canonical MxHP lifecycle, weapon-family projection/content, Explosive defense, validation/presentation, effect-policy closure, and D-16 balance/baseline review.** Earlier requirement/current-state sections below remain historical where they disagree. The unfiltered suite passes 122/122 (Testing.md). Full target formulas and worked examples are in [Stats and Modifiers](Stats%20and%20Modifiers.md).

```text
modified core = max(1, actor core + equipment + direct modifiers)
Lead(family) = max(0, floor(modified Six Shootin' / 2) + direct Lead modifiers)
Style = actor Base Style + floor(modified Taffyin' / 2) + direct Style modifiers
Sand = actor Base Sand + class Sand + direct Sand modifiers
```

- No actor authors Lead values; Lead is derived from modified Six Shootin'. Direct Lead modifiers apply on top and the result floors at 0. Style and Sand may remain negative.
  - Lead examples: Six 5 → `floor(2.5)` = 2; Six 4 → 2; Six 1 → 0; derived 2 plus direct Lead −3 → 0.
  - Style examples: Base Style 2 with Taffyin' 5 → 2 + 2 = 4; Taffyin' 4 → 4; Taffyin' 1 → 2; direct Style −3 on Base 2 with Taffyin' 1 → −1.
  - Sand examples: Base 1 + class 1 = 2; adding direct Sand −4 produces −2.
- All current `attack_ability` Moves use the weapon pipeline: weapon base plus matching offense, quality, family defense, outgoing piercing/decrease, and incoming marks/reduction. A Move total-damage percentage multiplies each hit; all current attack values use 100% as a placeholder. Direct `baseAmount` offense and direct Six Shootin' Move scaling are retired.
- D-08 gives Explosives `max(target Style, target Sand)` defensive subtraction. Lassos remain weapon base damage only and ignore Style/Sand.
- MxHP is spelled `mxHp` only and does not change during a Shootout. Outside fights current HP equals effective MxHP; journey injury applies last.
- Values round down generally, except D-14's explicit Poison round-up. Outgoing damage floors at 0 before incoming bonuses, and final damage floors at 0.
- The eleven-line weapon-stage order below remains the basis, with the D-08 explosive change and D-03 Move-scaling layer added.

## Requirements (from `Docs/Combat.md`)

Pipeline for a weapon attack (numbers are placeholders for balancing):

1. The attacker's current Chamber decides hit quality (see [Cylinders](Cylinders.md)).
2. Hit quality multiplies damage: Miss 0%, Graze 50%, Hit 100%, Critical Hit 150%.
3. Base damage comes from the weapon plus the relevant offensive stat (Lead, Explosive or Lasso).
4. The target's defensive damage types (Style and Sand) modify the damage, per the weapon family rules.
5. Resistances, damage piercing, damage decrease and flat modifiers are applied last.

Damage types:

- **Offensive**: Lead (base from Six Shootin', modified by Rodeos/items), Explosive (base from class), Lasso (weapon base damage only, never modified by stats — but modifiers like piercing and marks still apply, Open Question 3 answered).
- **Defensive**: Style (base from equipment and Taffyin'), Sand (base from equipment and class).
- **Resistances**: percentage reduction of effect potency, applied to bleed and poison (Open Question 7, answered) — handled in [Effects](Effects.md), but the stat lives here.

Weapon family rules:

| Family | Defensive interaction |
| --- | --- |
| Revolvers | Higher of target's Style/Sand reduces damage |
| Rifles | Target's Style increases damage, Sand lowers it |
| Shotguns | Target's Sand increases damage, Style lowers it |
| Explosives | Effect application over raw damage (minimal defensive interaction) |
| Lassos | Flat damage, ignores stats |

## Current state

**Implemented** (steps 1-5 of the implementation order):

- `Actors/BaseActor.gd` — extended `stats` (`defense: {style, sand}`, `resistances: {bleed, poison}`, `damage.lasso`) and `weapon.baseDamage`; `init()` duplicates source data and fills safe defaults (defense 0/0, resistances 0.0, lasso 0, melee baseDamage 2) so Shootout-time mutation never touches source data.
- `ShootoutActionResolver.calculateAttackDamage()` — the full pipeline: quality multiplier, weapon base + offensive stat, weapon family defense rules, then the live effect hooks (`applyOutgoingModifiers`/`applyIncomingModifiers`) for piercing, decrease and marks.
- Offensive stats per family: Lead uses the Rodeo-modified `stats.damage.lead` entry; Explosive adds the class `explosiveBase` from the class data file; Lasso and melee contribute no stat (lassos are weapon base damage only — decided).
- Weapon family rules: revolvers lose the higher of Style/Sand, rifles gain Style and lose Sand, shotguns gain Sand and lose Style; explosives/lassos/melee ignore defense. Attack abilities roll quality on their own amount but skip family rules (the ability amount isn't weapon damage).
- `Globals/CharacterStatCalculator.gd` — projects canonical equipment into fight data: Style/Sand, core stats, MxHP, matching weapon-family damage, the equipped weapon `definitionId` (for per-weapon combat stats), and belt space. Only supported modifiers affect combat; other affixes remain item details.
- Per-weapon base stats (Phase C item 3, 2026-12-21): each weapon base in `Data/Items/WeaponData.gd` authors a `baseStats` damage range, its own Cylinder `magazine` and its own position `ranges`; `ItemGeneration.generateWeapon()` rolls the instance base damage from the weapon's range (with `RARITY_STAT_BONUS` per rarity) instead of the family affix range. `Actors/BaseActor.gd` and the actor data carry the weapon `definitionId` into the fight.
- Supported equipment modifiers (the only ones that produce a combat value or a comparison delta): `sixShootin`, `highTailin`, `taffyin`, `style`, `sand`, `mxHp`, the equipped weapon's own family affix (`revolverDamage`/`rifleDamage`/`shotgunDamage`), a belt's top-level `beltSpace`, and — since commit 12 — the explosive damage lines (`gunpowderDamage`/`liquidSkullDamage`/`shrapnelDamage` through the shared `stats.damage.explosive.*` reads), `initiative` (the one authored initiative effect in the turn manager), `damageVsMarked` and `damagePiercing` (capped at the blocked amount, through the action resolver's shared effect hooks), `cylinderIncrease` (bounded extra chambers), `damageTakenReduction`/`damageTakenReductionTaunting` (the clamped incoming-percent lane shared with the taunt's authored buff), `mxHpHealTauntingPerTurn`, `silenceImmunity`, `negativeEffectPotencyReduction` (the documented bleed/poison resistance seam), and the fight-loot percents `lootGold`/`lootItems` (never Off-Trail rewards). Everything else in `Data/Items/AffixData.gd` (`turnOrder`, `mxEn`, `lassoDamage`, `lootGems`, `liquidSkullDuration`, `negativeEffectDurationReduction`, `poisonAffliction`, `bleedAffliction`) is excluded from generation and vendor stock with a recorded reason in `Globals/CombatStatRegistry.gd` `AFFIX_DECISIONS`; previously rolled legacy items keep their text, pricing and importability with no inferred mechanics. Equipment-granted Moves are implemented in commit 11 (`grantedMoves` on weapon/equipment bases, the shared loadout projection and Journal activation). Commit 12's registry is audited against `AffixData` by the content lint, so an unsupported new affix cannot slip into generation or vendor pricing.
- `Shootout.getModifiedStat()` — single stat-read seam used by turn initiative, action-resolver offense/defense, ability scaling and the in-fight stat panels; Rodeo modifiers apply first, then Party-owned journey modifiers (`eventStatModifiers`, supplied by `EventModifierProjector` from Party's saved modifier instances), then the shared flat effect modifiers from `Globals/CombatStatRegistry.gd`. Unsupported affixes still render as item detail and produce no combat delta. `Globals/CharacterStatCalculator.gd` reads the same registry's flat equipment affix list.
- Tests: `Tests/TestDamage.gd` covers the `Docs/Combat.md` worked example, family rules, lasso flatness, the damage floor, explosive class bases, melee, and Rodeo modifier routing. `Tests/TestEquipmentStats.gd` covers equipment-derived stats and preview/commit parity; `Tests/TestItemGeneration.gd` covers per-weapon base-stat rolls against the authored ranges.

## Design

### Stat model

Extend `BaseActor.stats`:

```gdscript
var stats = {
	"sixShootin": -1, "highTailin": -1, "taffyin": -1,
	"damage": {
		"lead": { "revolver": -1, "rifle": -1, "shotgun": -1 },
		"explosive": { "gunpowder": -1, "liquid": -1, "shrapnel": -1 },
		"lasso": -1,                    # unused at runtime; lassos ignore stats (kept for data completeness)
	},
	"defense": { "style": -1, "sand": -1 },
	"resistances": { "bleed": 0.0, "poison": 0.0 },   # 0.0-1.0 potency reduction
}
var weapon = { "type": null, "weapon": null, "baseDamage": 0 }
```

Defensive bases are derived from equipment + Taffyin' (Style) and equipment + class (Sand); the class contribution comes from the class data file in `Data/Shootout/Classes/` (decided — see [Cylinders](Cylinders.md)), and Explosive base damage likewise comes from the class. Until equipment data exists, actor data files carry explicit `defense` values and the derivation is a later pass (see `Docs/Combat.md` "Equipment").

### Damage calculation

New method on the action resolver, replacing the body of `resolveAttack()`:

```gdscript
func calculateAttackDamage(actingActor, targetActor) -> int:
	var quality = shootout.cylinderManager.hitQuality(actingActor.name)
	if quality is String:                       # special Chamber, handled by the caller
		return -1
	var base = actingActor.weapon.baseDamage + offensiveStat(actingActor)
	var qualityMult = Shootout.CHAMBER_DAMAGE_MULT[quality]    # [0.0, 0.5, 1.0, 1.5]
	var damage = base * qualityMult
	damage = applyWeaponFamilyRule(damage, actingActor.weapon, targetActor.stats.defense)
	damage = shootout.effectManager.applyOutgoingModifiers(actingActor, damage)   # piercing vs decrease
	damage = shootout.effectManager.applyIncomingModifiers(targetActor, damage)   # marks, flat modifiers
	return maxi(0, roundi(damage))
```

- `offensiveStat()` — Lead/Explosive: the matching `stats.damage` entry routed through `rodeoManager.getStatModifier()`; Lasso: 0 (weapon base only).
- `applyWeaponFamilyRule()` — a `match` on weapon family implementing the table above: `revolver: damage - max(style, sand)`, `rifle: damage + style - sand`, `shotgun: damage + sand - style`, `explosive: damage` (effects are the point), `lasso: damage`.
- Resistances do not touch weapon damage; they reduce bleed/poison potency at application time (see [Effects](Effects.md)).
- Melee stays a fallback for actors without a real weapon but should read a `baseDamage` from actor data instead of the hardcoded 2.

### Stat query conventions

All combat reads of stats go through a single helper so every modifier source stacks in one place:

```gdscript
func getModifiedStat(actor, statPath: String, baseValue):
	var value = baseValue
	value = rodeoManager.getStatModifier(actor, statPath, value)
	value += EventModifierProjector.totalFor(actor.eventStatModifiers, statPath)
	value = effectManager.getStatModifier(actor, statPath, value)
	return value
```

This lives on the shootout root (`Shootout.getModifiedStat`) so turn manager (initiative), action resolver (damage) and UI (display) all share it.

**Current/next:** the shared helper is the sole combat stat reader. `ShootoutActionResolver.offensiveStat()`/`targetDefense()`/ability scaling and `ShootoutTurnManager.createTurnOrder()` now call it instead of `rodeoManager` directly; `Shootout.actorStatsPayload()` displays the same values. Effect stat modifiers are flat, registry-validated and count down at turn end, while taunt defensive buffs reduce incoming damage and heal at the caster's turn start. Phase C item 2 authors the effect-bearing content: `Laudanum`/`SmellingSalts`/`NettlePouch` consumables, `Keep Your Head` (taunt buffs) and `Smoke Out` (silence).

## Files to create / modify

**Modify**

- `Actors/BaseActor.gd` — extend the `stats` shape; `init()` reads `defense`, `resistances` and `weapon.baseDamage` with safe defaults.
- `Globals/Shootout.gd` — `CHAMBER_DAMAGE_MULT` and weapon family constants.
- `Shootout/ShootoutActionResolver.gd` — `calculateAttackDamage()`, `offensiveStat()`, `applyWeaponFamilyRule()`; `resolveMove()` gains the same modifier hooks for damaging abilities.
- `Shootout/Shootout.gd` — `getModifiedStat()` helper; UI stat payload includes Style/Sand.
- `Shootout/UI/ShootoutUI.gd` + scene — Style/Sand labels in stat panels.
- Actor/weapon data files — fill in defense, resistances, weapon base damage.

## Testing

`Tests/TestDamage.gd`:

- The `Docs/Combat.md` worked example: Cylinder [2,3,1,0], second attack (Chamber 3), base 10 x 150% = 15, Style 4 / Sand 1 with a revolver -> 11.
- Rifle vs high-Style target out-damages rifle vs high-Sand target; shotgun mirror.
- Lasso damage is identical regardless of Six Shootin'.
- Damage never goes below 0; Miss deals 0 and applies no on-hit effects or mark consumption (decided and implemented).
- Rodeo and effect modifiers stack through `getModifiedStat()`; the effect half is the next implementation slice, with initiative, damage and UI sharing the same result.

## Implementation order

1. ✅ Stat model extension + data defaults.
2. ✅ `calculateAttackDamage()` with quality multiplier (on top of [Cylinders](Cylinders.md)).
3. ✅ Weapon family defense rules.
4. ✅ Modifier hooks (piercing/decrease/marks) — pass-through seams in place, wired when [Effects](Effects.md) lands.
5. ✅ Equipment-derived defense and supported equipment stats via `CharacterStatCalculator`.

## Open Questions

1. Do on-hit effects (bleed from a weapon, etc.) apply on a Miss (0% damage)? Proposed: no — a Miss applies nothing.
	- No
2. Can rifle/shotgun "defense increases damage" push damage above what a zero-defense target would take, or is the bonus capped at the target's contributed defense? (The `Docs/Combat.md` example implies uncapped; confirm.)
3. Exact rounding: round once at the end (proposed) or at each step?
4. Armor calculations and whether piercing/decrease stack with themselves — explicitly deferred in `Docs/Combat.md` Open Question 12 until armor calculations are built; this doc's step-5 hooks are the seam for that decision.
