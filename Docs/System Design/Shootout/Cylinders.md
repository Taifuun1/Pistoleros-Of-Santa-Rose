# Cylinders

The Cylinder system: every character's attack quality is decided by a sequence of Chambers built from their Magazines. Game-design rules live in `Docs/Combat.md` ("Overview > Cylinders", Open Questions 5, 6, 9).

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

> **Current implementation (Stats Phases 1–6):** Older “Current state” and implementation-order paragraphs below are historical pre-Phase-1 notes. Current Phase 1–6 behavior — including weapon-family projection, Explosive defense, effect policies, and Phase 6 balance — is recorded in [Stats and Modifiers](Stats%20and%20Modifiers.md) and the [Stats and Modifiers Implementation Plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md).
>
> **Cylinder correction (implemented):** `ShootoutCylinderManager` now uses the equipped weapon Magazine length (clamped 2–6) as the final Cylinder length; character/class entries beyond that length are silently ignored. `cylinderIncrease` is a canonical Cylinder pattern (length 2–6, int values −3..3) collected by `CharacterStatCalculator` into `stats.cylinderPatterns` and added to overlapping base Chamber positions without changing length. Legacy scalar `stats.cylinderIncrease` item values stay valid, sellable and descriptive but donate no pattern (D-01). Ordinary in-fight Cylinder modifiers still replace and apply after the pattern base. The code-level contract is recorded in [Cylinder Length and Pattern Fix Plan](../Iterative/Cylinder%20Length%20and%20Pattern%20Fix%20Plan.md).

## Requirements (from `Docs/Combat.md`)

- A **Cylinder** is a sequence of **Chambers**; a Chamber value (0-3) decides attack quality: 0 Miss, 1 Graze, 2 Hit, 3 Critical Hit.
- Each character, class and weapon has a **Magazine** — a partial cylinder pattern with Chamber values from -3 to 3. All Magazines are summed chamber-by-chamber into the final Cylinder, clamped to 0-3 (clamping, not wrapping — Open Question 6, answered).
- The **weapon Magazine determines the final Cylinder length**, which must be 2-6. Character and class entries beyond that length do not extend the Cylinder.
- Equipment `cylinderIncrease` provides a Cylinder pattern and adds its Chamber values at matching positions; it does not append or lengthen Chambers.
- Characters start combat at the beginning of their Cylinder. **Only weapon attacks advance the Cylinder** — Abilities, Items, Ducks and repositioning do not. When the Cylinder ends it wraps to the beginning.
- Special Chambers: **Reload** (the character spends their Move reloading and cannot attack) and **Jammed** (the attack instead applies a buff or debuff). Special Chambers cannot usually be modified except by special items, modifiers or Rodeos.
- The player can see both their own and enemies' Cylinders (Open Question 5, answered — UI covered in [Shootout UI](Shootout%20UI.md)).
- Cylinder effects can increase/decrease specific Chambers or the whole Cylinder, lasting until replaced or the fight ends (see [Effects](Effects.md)).
- Rodeos can warp Cylinders (e.g. Natural Gunslinger: cannot Miss or Graze — the reserved `set_hit_quality_floor` op).

## Current state

**Implemented** (steps 1-5 of the implementation order; UI display is implemented in [Shootout UI](Shootout%20UI.md)):

- `Shootout/ShootoutCylinderManager.gd` — builds Cylinders from character/class/weapon Magazines (special-Chamber priority weapon > class > character, numeric sum clamped 0-3, weapon Magazine length clamped 2-6 authoritative, all-Hit default `[2,2,2,2]` when the weapon has no usable Magazine), adds `stats.cylinderPatterns` contributions at overlapping indices without extending the Cylinder, tracks `chamberIndex`, `advance()`, `hitQuality()` (with Rodeo floor), and single-modifier `applyCylinderModifier()` / `clearCylinderModifier()` that re-derive from stored sources and patterns.
- Chamber constants and `CHAMBER_DAMAGE_MULT` live on `ShootoutCylinderManager` (not the `Shootout` autoload) so the resolver and headless tests can use them without autoloads.
- `ShootoutActionResolver` — `resolveAttack()` rolls hit quality: Miss/Graze/Hit/Crit multiply damage (0/50/100/150%) with per-quality damage-number colors; Reload spends the Move without attacking; Jammed fails the attack and applies the acting class's authored `jammed` effects payload; both advance the Cylinder. `resolveMove()` applies quality and advances only for `category: "attack_ability"` moves (decided); non-attack abilities bypass the Cylinder entirely. An attack ability's on-hit effects are applied after its damage, and an effect may author `target: "self"` — the Gunslinger's `Fan the Hammer` is the production example of an attack that loads the acting actor's own Cylinder.
- Class data in `Data/Shootout/Classes/*.gd` (decided) with class Magazines, ability lists, belt space and class stat bases; loaded into `Shootout.classesData`. Weapon Magazines live on each weapon base in `Data/Items/WeaponData.gd` (`magazine`), exposed through the id-keyed `magazines` lookup with family fallbacks for legacy/synthetic ids. Actor data and `Party.party` carry `characterClass` and `magazine`, and actor weapons project their `definitionId`.
- `ShootoutRodeoManager.getHitQualityFloor()` implements the `set_hit_quality_floor` op for always-on Rodeos (Natural Gunslinger floors at 2).
- Registration in `Shootout.spawnActor()`; unregistration in `ShootoutTurnManager.checkActorDead()` (guarded, headless-safe).
- Tests: `Tests/TestCylinders.gd` covers summing/clamping, weapon-authoritative length truncation and length-6 extension, short/long/multiple pattern overlap, legacy scalar inactivity, pattern special-Chamber safety, defaults, wrap-around, special priority, modifier replace semantics, the Rodeo floor, the resolver quality pipeline, attack-ability advancement, per-weapon Magazine lookup and the family fallback.

## Design

### Data

Magazines live on the data sources that already define a character:

```gdscript
# Data/Actors/Bandits/KipleyPistolero.gd — character Magazine
"magazine": [1, 0, 2],

# Data/Actors/** class data (new, see below) — class Magazine
"magazine": [0, 1, -1],

# weapon data (Data/Items or wherever weapons are defined) — weapon Magazine
"magazine": [2, -1, 0],
```

A Magazine is an Array of ints in -3..3, length 2-6. Special Chambers use string entries: `"reload"`, `"jammed"`. Special Chambers are never summed or clamped — a special Chamber in any Magazine overrides that slot in the final Cylinder (if multiple Magazines put special Chambers in the same slot, priority is weapon > class > character; see Open Questions). Only slots inside the weapon Magazine length participate; longer character/class Magazines are truncated for that weapon.

Class Magazines live in a dedicated `Data/Shootout/Classes/*.gd` folder (decided) — same `data` Dictionary convention as Moves/Items/Rodeos, loaded by the `Shootout` autoload into `Shootout.classesData`. Each class file holds the class name, class Magazine, class ability list, belt space and class-based stat bases (Sand defense, Explosive damage — see [Damage and Stats](Damage%20and%20Stats.md)). Actor data files reference the class by name via `"characterClass": "Gunslinger"`; unique named characters can carry their own overrides on top of the class data (see [Moves Items and Ducks](Moves%20Items%20and%20Ducks.md)).

### Runtime state

New manager `Shootout/ShootoutCylinderManager.gd` (`RefCounted`, `init(shootoutRoot)` like the others):

```gdscript
# actorName -> { cylinder: Array, chamberIndex: int, characterMagazine: Array,
#                classMagazine: Array, weaponMagazine: Array, modifier: Dictionary }
var cylinders = {}
```

- `registerActor(actor)` — builds the final Cylinder: **weapon Magazine length is authoritative**, sum the character/class/weapon Magazines per slot within that length, add equipped `cylinderIncrease` pattern values at overlapping indices, clamp numerics to 0-3, apply special-Chamber overrides, then apply any Cylinder effect modifier. Character/class entries beyond the weapon length are ignored (D-03 silent truncation). Stores the source Magazines and `stats.cylinderPatterns` pattern list (D-04) so effects can re-derive the Cylinder. A missing/empty weapon Magazine falls back to `[2, 2, 2, 2]` regardless of class/character data.
- `currentChamber(actorName)` — returns the Chamber the actor's next weapon attack uses.
- `advance(actorName)` — called by the action resolver **only after a weapon attack or an attack ability resolves** (decided: all abilities that are attacks advance the Cylinder; items, Ducks and repositioning never do, and non-attack abilities don't use the Cylinder at all — see [Moves Items and Ducks](Moves%20Items%20and%20Ducks.md)); wraps at the end.
- `hitQuality(actorName)` — returns the clamped value for the current Chamber, or a special-Chamber id. Routes through the Rodeo manager's `set_hit_quality_floor` so Natural Gunslinger clamps Miss/Graze up to Hit.
- `applyCylinderModifier(actorName, modifier)` / `clearCylinderModifier(actorName)` — implements the Cylinder effect type: `{ "chambers": "all" | [indices], "amount": int }`; re-sums and re-clamps. A new modifier replaces the previous one (per the stacking table in `Docs/Combat.md`).
- `unregisterActor(actorName)` — called from `ShootoutTurnManager.checkActorDead()`.

### Attack flow integration

In `ShootoutActionResolver.resolveAttack()`:

1. `quality = cylinderManager.hitQuality(actor)`.
2. `reload` — spend the Move without attacking (play a reload animation, show a "Reload" damage-number label), still advance the Cylinder.
3. `jammed` — attack fails; apply the Jammed buff/debuff authored on the acting actor's class data (`jammed: { target: "self"|"selectedActor", effects: [...] }`), advance the Cylinder.
4. Numeric quality — multiply damage: Miss 0%, Graze 50%, Hit 100%, Critical Hit 150% (placeholder percentages from `Docs/Combat.md`), then continue the pipeline in [Damage and Stats](Damage%20and%20Stats.md). A Miss still advances the Cylinder.

### Cylinder effects and Rodeos

- Effects modify Chambers through `applyCylinderModifier`; the manager re-derives the Cylinder from stored Magazines so modifiers never compound on already-modified values.
- Rodeo integration: extend `ShootoutRodeoManager.getStatModifier()` with a `getHitQualityFloor(actor)` query implementing the reserved `set_hit_quality_floor` op; the cylinder manager consults it in `hitQuality()`.

## Files to create / modify

**Create**

- `Shootout/ShootoutCylinderManager.gd` — the manager (done).
- `Data/Shootout/Classes/*.gd` — class data incl. class Magazines, shared with [Moves Items and Ducks](Moves%20Items%20and%20Ducks.md) (done: 5 class files).
- `Tests/TestCylinders.gd` (done).

**Modify**

- `Globals/Shootout.gd` — load `Data/Shootout/Classes` into `classesData` (done; Chamber constants live on the manager instead of the autoload for headless testability).
- `Shootout/Shootout.gd` — instantiate the manager; `registerActor` in `spawnActor()`.
- `Shootout/ShootoutActionResolver.gd` — hit quality lookup, special Chambers, multiplier, `advance()`.
- `Shootout/ShootoutTurnManager.gd` — `unregisterActor` on death.
- Actor/weapon data — add `magazine` fields.
- `Shootout/ShootoutRodeoManager.gd` — implement `set_hit_quality_floor`.

## Testing

`Tests/TestCylinders.gd`:

- Magazine summing and 0-3 clamping, incl. negative Magazine values.
- Wrap-around after the last Chamber; non-attack acts do not advance.
- Special Chambers: Reload spends the Move, Jammed applies its effect, neither is changed by cylinder modifiers.
- Cylinder modifiers re-derive correctly and replace (not stack with) previous ones.
- `set_hit_quality_floor` raises 0/1 Chambers to 2.
- Smoke: a full Shootout where a known Cylinder produces the expected quality sequence.

## Implementation order

1. ✅ Manager + summing/clamping + actor registration.
2. ✅ `resolveAttack` integration: quality multiplier + advance.
3. ✅ Special Chambers (Reload, Jammed).
4. ✅ Cylinder modifiers + Rodeo floor op.
5. ✅ Class data files and Magazine authoring (placeholders).
6. ✅ UI display (implemented, see [Shootout UI](Shootout%20UI.md)).

## Open Questions

1. ~~Where does class data live~~ — **decided**: new `Data/Shootout/Classes/*.gd` folder; actor data references the class by name via `characterClass`.
2. Special Chamber conflict priority when several Magazines put special Chambers in the same slot (weapon > class > character proposed).
3. ~~Exact Jammed outcome per weapon/class: is the buff/debuff defined on the weapon, the class, or globally?~~ — **decided/implemented**: the acting actor's class data owns `jammed: { target, effects }`; broader payload redesign is deferred.
4. Do cylinder effects with `"chambers": [indices]` use absolute indices or indices relative to the current Chamber?
