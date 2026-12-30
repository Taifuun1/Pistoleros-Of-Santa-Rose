# Effects

Combat effects: afflictions (bleed, poison, marks), buffs (damage piercing), debuffs (damage decrease, cylinder modifiers, silence) and control effects (taunt). Game-design rules live in `Docs/Combat.md` ("Effects", incl. the stacking summary table, and Open Questions 7, 8, 11, 14).

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

## Requirements (from `Docs/Combat.md`)

| Effect | Behavior | Stacks? | Duration | Removed by |
| --- | --- | --- | --- | --- |
| Bleed | Damage at the start of each of the afflicted character's Turns | Combined stacks; every two total stacks deal one damage before resistance | Until healed | Healing items/abilities |
| Poison | One pooled stack; Round-start damage `ceil(total × (1 − resistance))`; 35% wear-off at Round end | Yes: damage and finite duration add, unlimited stays unlimited | Optional `rounds`; unlimited if absent | Cleanse removes half rounded up (minimum 1), expiry |
| Cylinder | Increases/decreases Chambers (specific or whole Cylinder) | Replaces previous | Until modified or fight ends | Another cylinder modifier, fight end |
| Mark | After one full Round becomes active; damage to the marked character deals extra damage/effects and consumes it | No | Until consumed or cleansed; expires after a turn or two if never triggered (Open Question 8) | Triggering, cleanse, expiry |
| Damage type mark | Damage of a specific type deals extra damage; keeps the mark for the Round | No | One Round | Cleanse, round end |
| Damage piercing | Pierces a defensive damage type, only up to the blocked amount | Yes, to a limit; typed effects apply only to matching damage, untyped to all | Amount of turns | Expiry |
| Damage decrease | Decreases damage against a defensive damage type | Yes, to a limit; typed effects apply only to matching damage, untyped to all | Amount of turns | Expiry |
| Taunt | Caster taunts the friendly positions allies stand on; attacks targeting a taunted position redirect to the caster; caster gains defensive buffs | - | Amount of Rounds; not broken by anything else (Open Question 11) | Expiry |
| Silence | Blocks Move categories `ability` and `attack_ability`; Ducks and belt Items remain available; there is no basic Attack action | - | Amount of turns | Expiry |
| Heal | Instantly restores HP (beneficial; never picked by random cleanses) | n/a | Instant | n/a |
| Heal over time | Restores HP at the start of the actor's Turn (beneficial) | Yes | `turns` | Expiry |

- Resistances are a percentage reduction of effect potency and apply to bleed and poison (Open Question 7, answered).
- Marks can be cleansed with items or abilities; cleanses exist for bleed and poison too.

## Current state

**Implemented** (steps 1-5 of the implementation order; UI effect icons are pending with [Shootout UI](Shootout%20UI.md)):

- `Shootout/ShootoutEffectManager.gd` — the full effect set: **combined-stack bleed** (every two total stacks deal one damage before resistance; healing and cleanses remove stacks through the same path), poison (one pooled stack; finite applications add damage/duration; Round-start `ceil(amount × (1−resistance))`; 35% wear-off and rounds countdown at Round end; cleanse removes half rounded up with minimum 1), mark (priming -> active after one Round, bonus damage + follow-up effects consume it, expiry, cleanse), damage-type mark (one Round), damage piercing/decrease (turn countdown, stack limit), silence (turn countdown), taunt (round countdown, per-position redirect plus authored defensive buffs), flat `stat_modifier` instances and the Cylinder effect type delegated to the cylinder manager.
- Stat modifiers are flat and validated through the shared `Globals/CombatStatRegistry.gd`: only `fully_supported` flat paths (`sixShootin`, `highTailin`, `taffyin`, `style`, `sand`, `mxHp` and the Lead/Explosive damage paths) may be modified. `getStatModifier()` sums active instances, `onTurnEnd()` counts them down, and a dead source removes them. Party-owned journey modifiers are a separate source read between Rodeo and these per-fight effects; they never enter `ShootoutEffectManager.effects` or its turn/round countdowns.
- Taunt's defensive buffs (`damageTakenReduction` percent incoming reduction, `mxHpHealPerTurn` flat turn-start heal) live on the taunt effect payload, share its Rounds lifecycle and expire/cleanse with the taunt (and with the caster's death).
- Resistances are percentage potency reduction applied at tick time (`stats.resistances.bleed/poison`).
- Damage pipeline hooks (`applyOutgoingModifiers`/`applyIncomingModifiers`) are live: typed piercing/decrease applies only to matching attack damage, untyped equipment/effects apply to all types; piercing reclaims only the amount actually blocked, decrease subtracts flat, active marks add bonus damage and apply follow-up effects, and damage-type marks match the attack's weapon type. `damageVsMarked` applies to primed, active and damage-type marks.
- Lifecycle wiring in `Shootout.gd`: `onTurnStart` before a turn (bleed kills are checked before the actor acts), `onTurnEnd` in `finishTurn()`, `onRoundEnd`/`onRoundStart` around the turn-order rebuild with a post-poison death sweep; taunt redirect for both sides in the shared target-set pipeline (`resolveActTargetSet()`), including one redirected hit per protected position for multi-target acts.
- Rodeo ops `apply_effect`, `cleanse_effect` and `modify_cylinder` route into the effect manager (warn-and-skip when it's absent).
- Positioning disruption (commit 22): the Move effect op `disrupt_position` (`direction`, `amount`) moves its target through the occupancy-aware squeeze movement, clamped to columns 1–4 (a shove past the front or back edge is a no-op), refusing dead targets and classes with `positionImmune` (the Bottle Courage Bulldozer's trait). Because disruption Moves target the opposing side, the shared target-set taunt redirect applies: a shove aimed at a taunted position lands on the taunter. `disruptDestination()` is the single destination calculation used by both the resolver and AI scoring.
- Move/item `effects` lists are dispatched after instant damage/healing by the action resolver. Attack abilities dispatch their on-hit effects on a hit and none on a Miss or special chamber; an effect may author `target: "self"` to land on the acting actor instead of the resolved target (Gunslinger `Fan the Hammer`).
- Tests: `Tests/TestEffects.gd` covers every behavior listed in the testing section below.

### Next slice — effect/stat seams

`getStatModifier()` and taunt's defensive buffs are implemented. Consumers now read the shared helper, and the content lint rejects unknown effect stat paths. Remaining work here is narrower:

1. ~~Define the supported combat stat-path registry and modifier payload/order.~~ Done: `Globals/CombatStatRegistry.gd`; `Stat_modifier` is flat-only and validated in `TestContentLint`.
2. ~~Implement data-driven effect stat modifiers and route initiative, offense and UI through the shared root helper.~~ Done; turn/initiative, damage and the Shootout stat panels all call `Shootout.getModifiedStat()`.
3. ~~Add taunt's authored defensive buffs with the same lifecycle as its redirect.~~ Done; they live on the taunt payload (Rounds/expiry/death).
4. `stat_modifier` content is authored: the Gunslinger's `Dead Eye` raises the flat `damage.lead.revolver`/`rifle`/`shotgun` paths for two Turns. Phase C item 2 adds authored effect content: `Keep Your Head` (taunt defensive buffs `damageTakenReduction`/`mxHpHealPerTurn`, granted by the Pine Pitch Stetson), `Smoke Out` (silence, granted by the Six Feet Under Belt), and the `Laudanum` (heal-over-time), `SmellingSalts` (bleed/poison cleanse) and `NettlePouch` (poison/bleed) consumables. World-space effect icons and unsupported equipment affixes remain future/later work.

## Design

### Manager

New manager `Shootout/ShootoutEffectManager.gd` (`RefCounted`, `init(shootoutRoot)`):

```gdscript
# actorName -> { effectType: [effectInstance, ...] }
var effects = {}

# effectInstance shapes per type:
# bleed:            { amount, source }
# poison:           { amount, roundsLeft, source }
# mark:             { state: "priming"|"active", extraDamage, effects: [], roundsUntilExpiry, source }
# damage_type_mark: { damageType, extraDamage, source }
# piercing/decrease:{ damageType, amount, turnsLeft, source }
# silence:          { turnsLeft, source }
# taunt:            { casterName, roundsLeft, positions: [int] }   # stored on the caster
```

Core API, consumed by the action resolver (moves/items apply effects), the cylinder manager, the targeting manager (taunt redirect) and the UI (effect icons):

- `applyEffect(targetName, effect)` — handles per-type stacking rules: bleed adds stacks to the combined total; poison appends; mark/damage-type-mark replace; piercing/decrease append up to a cap; cylinder delegates to `cylinderManager.applyCylinderModifier()`.
- `onTurnStart(actorName)` — bleed tick: every two combined stacks deal one damage before `stats.resistances.bleed`; mark priming/expiry countdown.
- `onRoundStart()` — poison tick on every afflicted actor (reduced by `stats.resistances.poison`).
- `onRoundEnd()` — poison wear-off (multiply each stack's amount by 0.65, drop stacks below 1), damage-type-mark cleanup, taunt round countdown.
- `onTurnEnd(actorName)` — piercing/decrease/silence turn countdown.
- `cleanse(targetName, effectType, amount)` — removes afflictions; `"random"` picks a random affliction (implements the Rodeo `cleanse_effect` op).
- `getStatModifier(actorName, statName)` / `applyOutgoingModifiers()` / `applyIncomingModifiers()` — queries used by [Damage and Stats](Damage%20and%20Stats.md) (initiative/debuff modifiers, piercing vs defense, mark bonus damage on hit).
- `redirectTaunt(actingSide, targetName)` / `redirectTauntSet(actingSide, targetNames)` — if a target's position is taunted, returns the caster instead; the set form preserves one redirect per protected position (see [Positions and Targeting](Positions%20and%20Targeting.md)).
- `isSilenced(actorName)` — gates the Moves act menu and enemy AI (see [Moves Items and Ducks](Moves%20Items%20and%20Ducks.md)).
- `unregisterActor(actorName)` — on death; also removes taunts whose caster died and marks sourced by the dead actor.

### Turn/round hooks

Wire into the existing lifecycle (see [Turns and Initiative](Turns%20and%20Initiative.md)): `onTurnStart` at the top of `Shootout.startCurrentTurn()` (bleed damage can kill — check death before giving control), `onTurnEnd` in `finishTurn()`, `onRoundStart`/`onRoundEnd` around `createTurnOrder()` in `_on_actor_done()`.

### Data

Effects are fields on Move/Item data (and future Duck data), keeping acts data-driven:

```gdscript
# Data/Shootout/Moves/VenomRound.gd (example)
"effects": [
	{ "op": "apply_effect", "effect": "poison", "amount": 3, "rounds": 3 }
],

# Data/Shootout/Items/Antidote.gd (example)
"effects": [
	{ "op": "cleanse_effect", "effect": "poison", "amount": 1 }
]
```

The action resolver passes `data.effects` to `effectManager.applyEffect()` after instant damage/healing. Item target-side data (`"side": "player"`) already supports friendly-target cleanses.

### Rodeo integration

Move the reserved `cleanse_effect` op from warn-and-skip to `effectManager.cleanse()`. Rodeos that apply effects (e.g. a Rodeo that poisons on `turn_end`) use the same `apply_effect` op shape as moves, dispatched by the Rodeo manager into the effect manager.

## Files to create / modify

**Create**

- `Shootout/ShootoutEffectManager.gd`.
- `Tests/TestEffects.gd`.

**Modify**

- `Shootout/Shootout.gd` — instantiate the manager; add the four lifecycle hooks.
- `Shootout/ShootoutActionResolver.gd` — apply `data.effects` from moves/items; consult marks and piercing in damage calc.
- `Shootout/ShootoutTargetingManager.gd` — taunt redirect check in `isValidTarget()`/target selection.
- `Shootout/ShootoutTurnManager.gd` — `unregisterActor` on death.
- `Shootout/ShootoutRodeoManager.gd` — route `cleanse_effect` / `apply_effect` into the effect manager.
- `Actors/BaseActor.gd` — `stats.resistances` (with [Damage and Stats](Damage%20and%20Stats.md)).
- `Shootout/UI/ShootoutUI.gd` — effect icons on actors and in the stats panels (see [Shootout UI](Shootout%20UI.md)).

## Testing

`Tests/TestEffects.gd`:

- Bleed: one/two/three/four combined stacks tick correctly (two stacks per damage before resistance); healing removes authored stacks through the cleanse path; resistance reduces potency; death during a tick is handled.
- Poison: stacks accumulate, tick at round start, wear off 35% per round end.
- Mark: primes for a Round, bonus damage consumes it; expiry after the configured turns; cleanse removes it.
- Piercing caps at the amount actually blocked by defense.
- Taunt redirects single- and multi-target attacks for each protected position and expires after its Rounds.
- Silence blocks Move categories `ability` and `attack_ability`; Ducks and belt Items remain available, and there is no basic Attack action.
- Death of a taunt caster / mark source cleans up their effects.
- Positioning disruption (commit 22): `disrupt_position` moves the target, refuses row edges/dead/`positionImmune` targets, and the taunt redirect applies to a shove.

## Implementation order

1. ✅ Manager skeleton + hooks + `applyEffect`/`cleanse` with bleed and poison.
2. ✅ Marks and damage-type marks + damage pipeline queries.
3. ✅ Piercing/decrease + silence.
4. ✅ Taunt redirect, including the per-position multi-target set form.
5. ✅ Rodeo ops and move/item `effects` dispatch (authoring effect-bearing content pending).
6. UI icons (pending, see [Shootout UI](Shootout%20UI.md)).

## Open Questions

1. Exact numbers per effect (bleed/poison base amounts, mark bonus damage, piercing caps, poison wear-off ~35%) — balance pass; all values in data files, not code. Any placeholder is fine for now (confirmed).
2. Does healing remove the whole bleed stack or one stack per heal (proposed: whole stack — "won't stop until healed")?
- Updated Bleed behaviour:
- Bleed applies stacks of bleed
- Multiple stacks equate to damage eg. 2 stacks = 1 damage
- Bleed healing removes stacks
3. Does silence also hide already-known ability tooltips, or just block use?
- Just block use, don't block information
5. Decided placeholder (implementation detail): piercing/decrease amounts sum across types and are capped at the total blocked amount; per-type blocked breakdowns can come with the armor calculations from `Docs/Combat.md` Open Question 12.
4. Mark expiry counts the priming Round or starts after activation ("expires after a turn or two")? Any placeholder is fine for now (confirmed); pick one when implementing.
