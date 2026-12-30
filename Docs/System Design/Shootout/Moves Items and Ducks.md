# Moves, Items and Ducks

The acts a character can take on their Turn: weapon attacks, class/equipment Abilities (Moves), consumable Items, and defensive Ducks — plus belt space and the 4-move limit. Game-design rules live in `Docs/Combat.md` ("Overview > Character moves", "Items", "Classes").

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

## Requirements (from `Docs/Combat.md`)

- Max **4 moves** to choose from in a Shootout per character; if a character has more, they are activated/deactivated outside fights. More belt space generally means fewer activated moves.
- Move types:
  - **Attacks** — attack target(s) with the held weapon.
  - **Abilities** — class abilities (utility-focused) and equipment abilities (damage-focused).
  - **Items** — consumables; amount brought to a Shootout is decided by **belt space**; limited amounts, bought in towns. Healing (instant or over time, single/multi target, usable on allies), Affliction (apply afflictions to enemies), Cleanse (single/multi target, usable on allies).
  - **Ducks** — defensive moves that apply buffs to allied characters.
- Using an item takes a Move; items can target allies in any position (Open Question 13, answered).
- Silence blocks Abilities only (Open Question 14, answered).
- Only weapon attacks advance the Cylinder; Abilities, Items, Ducks and repositioning do not (see [Cylinders](Cylinders.md)).
- Class decides which ability types a character has (per-class ability lists in `Docs/Combat.md` "Classes"); unique named characters can have unique moves.

## Current state

**Implemented** (loadouts, belt space, item consumption, Duck mechanics, silence/position filtering, multi-target act sets and commit 11's canonical class/equipment Move grants with Journal activation and persisted selection; richer belt editing remains deferred).

- Character loadouts are data-driven: actor data and `Party.party` carry `moves` (final activated list, max 4) and `items` (belt contents); `ActorBase.applyLoadoutLimits(beltSpace)` enforces the 4-move cap and the effective belt space with warn-and-truncate (belt space -1 = uncapped when class data is unknown). For Party actors, `CharacterStatCalculator` supplies class belt space plus equipped-belt bonuses; enemies retain class-data belt space. Class belt space comes from the class files in `Data/Shootout/Classes` (decided).
- Grants (commit 11): classes declare canonical `moves` (unimplemented design text lives in `futureAbilities`), weapon/equipment bases declare optional `grantedMoves`, and `Globals/CombatLoadoutProjector.gd` resolves direct/innate, class and equipment grants into the member's active selection. `Party.activateMove`/`deactivateMove` own the Journal selection, the last offensive Move stays protected, and Party snapshots persist the selection (domain version 2, save version 3 migration).
- Move data carries `category`: `ability` (utility; blocked by silence), `attack_ability` (fires the weapon; advances the Cylinder — see [Cylinders](Cylinders.md)), `duck` (defensive buffs; effects only, no damage, never advances the Cylinder — decided).
- Ducks live in `Data/Shootout/Moves/` with `category: "duck"` (decided) — first placeholders: Duck Down (self-taunt) and Hold Steady (heal over time).
- Phase C item 2 (2026-12-21): the legacy `Pistolero.gd` move dict became the real `Draw` attack ability (Six Shootin' scaling, `Shoot` animation) granted to the Pistolero actor; `Scratch` was renamed `Claw` as the animal melee attack ability reserved for future animal Shootout actors. `TestContentLint` requires every shipped Move to have a production class/actor/equipment consumer, with `Claw` as the declared animal-only exception, validates Item effect lists and checks equipment grants. Content breadth: `Keep Your Head` (duck; taunt with `damageTakenReduction`/`mxHpHealPerTurn`) is granted by the Pine Pitch Stetson and `Smoke Out` (ability; `silence` for two Turns) by the Six Feet Under Belt; the consumables `Laudanum` (`heal_over_time`), `SmellingSalts` (bleed + poison cleanse) and `NettlePouch` (poison + bleed) are sold at the Lazysprings General Store and carried by bandit belts. `TestActs` resolves the production Items and granted Moves; `TestMoveGrants` equips the authored granting gear and activates both grants.
- Item use consumes exactly one instance from the belt at resolution time (unknown items are not consumed), even when the item targets a multi-target set; the acts panel is rebuilt from the remaining list on open.
- `positions.type: "multi"` acts (Doctor's Kit and future multi abilities) resolve as one ordered target set through `Shootout.resolveActTargetSet()`: one Move/item/Cylinder cost, per-target damage/healing/effects, dead/empty sets charge nothing.
- Belt reductions cannot silently truncate the persistent loadout: an equipment swap that would leave more belt items than the projected `beltSpace` fails with **Belt loadout too large** (`belt_loadout_too_large`), shown next to the Equip action, and mutates nothing. The persistent belt arrays are neither copied into nor consumed from shared inventory by this iteration — they remain a separate, deliberately unexamined item source until belt editing is designed.
- Effects can heal: `effect: "heal"` (instant) and `heal_over_time` (ticks at the actor's turn start for `turns`) in the effect manager; both are beneficial (never picked by random cleanses).
- Effects can disrupt positioning (commit 22): the `disrupt_position` op (`direction`, `amount`) shoves a target along the row through the occupancy-aware squeeze movement. Ranges come from the Move's authored `positions` (Line Rider's `Lasso Yank` works from columns 2–3 and targets enemy columns 1–2; the Bulldozer's `Shoulder Charge` works from column 1 and targets columns 2–3), the shove is clamped to columns 1–4, and `positionImmune` classes (the Bulldozer) cannot be displaced.
- Attack abilities apply their `effects` on a hit (none on a Miss or special chamber): `Grazing Shot` leaves bleed on the target and `Fan the Hammer` loads the shooter's own Cylinder. An effect dict may author `target: "self"` to resolve on the acting actor instead of the selected target; every other effect lands on the resolved target.
- Filtering: `ShootoutTargetingManager.usableMoves()` drops moves unusable from the acting character's current column and (when silenced) everything except Ducks.
- Journal Move selection (Party Patches 3–4): `Party.getMoveLoadoutSnapshot()` projects available direct/class/equipment grants with active state, offensive flag and presentation metadata (`description`, `category`, valid `actorUser` columns, optional `icon`, source slot). The Character tab renders each grant as an outlined active/inactive icon button (`UI/Journal/MoveArt.gd`, shared with `ShootoutAct.gd`; fallback `Assets/Icons/Moves.png`), with provider-field tooltips for name, description, category, source, state and usable positions. `Party.activateMove()`/`deactivateMove()` remain the only writers and enforce grants, the four-Move cap, last-offensive protection, management policy and atomic gear-swap protection; success refreshes the active tab once through `partyChanged`, while rejected commands show readable feedback and mutate nothing. Menu/equipment support remains in `Party`; richer belt editing is deferred.
- Tests: `Tests/TestActs.gd` covers loadout caps, item consumption, duck semantics, heal-over-time, the usable-move filter, positioning disruption through the resolver and turn manager, attack-ability on-hit effects on a hit versus none on a Miss, `target: "self"` effect routing, and the four production Gunslinger Moves end to end. `Tests/TestMoveGrants.gd` covers canonical grants and swap gating; `Tests/TestMoveGrantFlow.tscn` covers the real Journal icon command reaching Party and the Shootout plus provider-driven Move tooltip metadata; `Tests/TestCharacterTab.tscn` covers Move icon/outline/tooltip rendering, activation/deactivation feedback, management policy and focus restoration.

## Design

### Character loadout

Actor data gains explicit loadout fields, replacing the hardcoded arrays on `ShootoutActor`:

```gdscript
# Data/Actors/Named People/WalkerLangley.gd (and Party data)
"moves": ["Sharp Shot", "Draw"],      # activated abilities, max 4
"items": ["Paregoric", "Paregoric"],  # contents of the belt, max = belt space
"beltSpace": 1,
"characterClass": "Gunslinger",
```

`ShootoutActor.init()` reads them with safe defaults. Class ability lists and belt space come from the class data file in `Data/Shootout/Classes/` (decided — actors reference their class via `characterClass`; see [Cylinders](Cylinders.md)). The Shootout loadout is the class abilities intersected with the actor's activated `moves` (max 4) plus any equipment abilities; belt space is the class/equipment value capping `items`. Out-of-combat move activation/deactivation and belt management are overworld/UI concerns outside this doc; the Shootout just receives the final loadout.

### Move data, unified

Extend the existing move/item Dictionary shape with effect lists (shared with [Effects](Effects.md)) and an explicit `category`:

```gdscript
# Data/Shootout/Moves/MarkedForDeath.gd (example ability)
var data = {
	"name": "Marked for Death",
	"description": "Mark an enemy",
	"category": "ability",            # ability | attack_ability | duck
	"baseAmount": 0,
	"side": "enemy",
	"positions": { "type": "single", "actorUser": [1, 2, 3], "targets": { "columns": [1, 2, 3, 4] } },
	"effects": [
		{ "op": "apply_effect", "effect": "mark", "extraDamage": 4 }
	],
	"animations": [ ... ]
}
```

- `category: "ability"` — utility; blocked by silence.
- `category: "attack_ability"` — equipment-style damage abilities that also fire the weapon. **Decided**: all abilities that are attacks advance the Cylinder exactly like basic attacks; items, Ducks and repositioning never do. Non-attack abilities don't interact with the Cylinder mechanic at all (no hit quality roll, no advance).
- `category: "duck"` — defensive buffs for allies; `side: "player"`.

The resolver dispatches: instant damage/heal as today, then every `effects` entry through `effectManager.applyEffect()`.

### Ducks

Ducks are not a new act type at the code level — they are moves with `category: "duck"` and `side: "player"` whose effects are buffs (stat modifiers, piercing, heals-over-time, taunt). This reuses the acts panel, targeting validation and effect plumbing. Examples from `Docs/Combat.md` class lists: self-increase damage type defense (Bottle Courage Bulldozer), self-taunt position.

Rationale for not adding `ACT_TYPE_DUCKS`: the UI already has a Moves menu; Ducks appear there with a distinct icon/color. If the UI later wants a dedicated Duck button, the category field makes filtering trivial.

### Items and belt space

- Using an item **consumes it**: `resolveItem()` removes one instance from `actor.items` after a successful resolution; the acts panel is rebuilt from the remaining list, so empty belts show no items.
- `side: "player"` items target any ally regardless of position (already supported by targeting; range enforcement for items stays permissive per Open Question 13).
- Over-time healing items apply a `heal_over_time` effect via the effect manager rather than instant healing.

### Silence

`Shootout._on_shootout_ui_move_acts_requested()` filters out `category` in `["ability", "attack_ability"]` when `effectManager.isSilenced(actor)`. Ducks and belt Items remain available. There is no basic Attack action; enemy AI applies the same availability filter (see [Enemy AI](Enemy%20AI.md)).

## Files to create / modify

**Create**

- `Data/Shootout/Ducks/*.gd` — Duck definitions (or keep Ducks in `Data/Shootout/Moves` with `category: "duck"`; proposed: same folder, fewer loaders).
- `Tests/TestActs.gd`.

**Modify**

- `Actors/BaseActor.gd` / `ShootoutActor.gd` — loadout fields from actor data instead of hardcoded arrays.
- `Shootout/ShootoutActionResolver.gd` — effect dispatch, item consumption, category handling.
- `Shootout/Shootout.gd` — silence filtering in `moveActsRequested`, act panel rebuild after item use.
- `Globals/Shootout.gd` — category constants if needed; load `Data/Shootout/Classes` into `classesData`.
- Actor data files — `moves`, `items`, `characterClass`; class files in `Data/Shootout/Classes/` carry ability lists and belt space.

## Testing

`Tests/TestActs.gd`:

- Item use consumes exactly one instance; empty item list empties the acts panel.
- Ducks target only allies and apply their buff; they do not advance the Cylinder.
- Silenced actors cannot pick abilities but can attack, use items and Duck.
- Moves with `actorUser` restrictions are filtered (with [Positions and Targeting](Positions%20and%20Targeting.md)).
- The 4-move cap is enforced on loadout validation (warn when data exceeds it).

## Implementation order

1. ✅ Loadout fields on actor data; hardcoded arrays removed.
2. ✅ Item consumption + panel rebuild.
3. ✅ `category` field + effect dispatch in the resolver.
4. ✅ First Ducks (taunt, heal-over-time) on top of [Effects](Effects.md).
5. ✅ Silence + position filtering.
6. ✅ Class ability lists + equipment abilities: class grants are authored (commit 11), and every prose line of every class is now an executable grant. Commit 17 covered Bobtail Guard, Dust Whisperer, Line Rider and Bottle Courage Bulldozer; commit 22 added the two positioning-disruption Moves; Phase C closed the Gunslinger's last four lines as `Fan the Hammer` (attack + own Cylinder), `Grazing Shot` (attack + bleed), `Dead Eye` (lead damage self-buff) and `Shake It Off` (bleed cleanse), which required the resolver's attack-ability on-hit effect dispatch and the `target: "self"` effect target. All five classes carry an empty `futureAbilities`, and `TestContentLint` rejects any class that reintroduces prose.

## Open Questions

1. ~~Do attack_abilities that fire the weapon advance the Cylinder?~~ — **decided**: yes, all attack abilities advance it; non-attack abilities don't use the Cylinder at all.
2. Ducks in the Moves folder vs. a separate `Data/Shootout/Ducks` folder (proposed: same folder).
3. Is the 4-move cap validated at data load (warn) or enforced silently (truncate)? (First pass: warn and truncate.)
4. Can a character bring duplicates of the same item (current hardcoded data suggests yes)?
