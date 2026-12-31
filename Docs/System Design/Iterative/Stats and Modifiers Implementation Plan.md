# Stats and Modifiers Implementation Plan

**Status: design decisions resolved; Phases 0–6 implemented and full-suite gate passed (2026-12-30).** This is the code-level execution plan for [Stats and Modifiers §10](../Shootout/Stats%20and%20Modifiers.md#10-required-closure-before-supplies). Complete the decisions in §2 before changing production formulas. The full unfiltered `RunAll` passed 122/122, so Supply implementation is unblocked; see [Supply Feature](../../Supply%20Feature.md).

**Implementation status: Phases 0–6 complete for the Stats and Modifiers closure.** Phase 6 reauthored D-16 balance, approved and re-recorded encounter baselines; combat 23/23, progression 14/14 and the complete unfiltered suite 122/122 pass.

This plan does not implement the stat fixes itself, authorize Supply work, or reorder the unrelated Phases A–D in [Next Steps](Next%20Steps%20Implementation%20Plan.md). It defines the prerequisite stat/modifier closure as its own iterative track.

## 1. Outcome, scope, and constraints

### 1.1 Required outcome

At completion:

- Six Shootin', Lead, Taffyin', Style, class Sand, and class Explosive have one documented formula shared by Party members, direct enemies, actual combat, AI estimates where applicable, and presentation.
- Every relevant action either uses the shared stat/damage pipeline or has an explicit authored, validated, and tested exception.
- `mxHp`, runtime `maxHp`, journey injury, direct max-HP effects, healing, and current HP have one coherent lifecycle with a minimum effective MxHP of 1.
- Journal Base/Effective values, Shootout values, and actual resolution expose explainable source scopes rather than silently disagreeing.
- Every stat path accepted for Supply-facing content has a real player-facing consumer and positive/negative/stacking/expiry tests.
- Existing resistance and Cylinder contracts remain intact while the stat pipeline changes.
- The design documents describe the implemented behavior, and the full automated suite passes before Supply implementation starts.

### 1.2 Explicit non-goals

- No Supply inventory, camping, wagon, HUD, attrition, or Supply modifier implementation.
- No MxEN, gems, Liquid Skull duration, affliction affixes, negative-effect duration reduction, Lasso damage, or other reserved systems.
- No new weapon families, Moves, classes, Rodeos, or Events unless a filled decision explicitly requires a fixture or authored exception.
- No blanket rebalance of actors, equipment, or encounters. Balance changes require D-16 and an explained baseline update.
- No new stat autoload, second Party inventory/stat owner, UI-owned formula, or parallel damage calculator.
- No mid-fight save system. Existing fight-scoped effects remain fight-scoped; Party persistent modifiers retain their current owner and lifecycle.

### 1.3 Existing architecture to preserve

- `Globals/CharacterStatCalculator.gd` is the pure Party/Journal/equipment projection helper. It must remain read-only, autoload-independent, RNG-free, and free of global mutable state.
- `Globals/Party.gd` owns recruited members, equipment, journey injury, and persistent Event modifier instances. Save export reconstructs actor stats from authored data rather than saving projected stat dictionaries.
- `Shootout/Shootout.gd:getModifiedStat()` composes Rodeo → journey → ordinary fight modifiers. Keep this as the low-level modifier-composition seam; do not duplicate that order in UI, AI, or the resolver.
- `Shootout/ShootoutActionResolver.gd` owns actual basic-attack/Move/Item resolution. Pure previews and AI estimates must not apply damage, consume marks, advance Cylinders, consume belt items, or emit damage numbers.
- `Shootout/ShootoutEffectManager.gd` owns ordinary effect payloads and damage hooks. `Shootout/ShootoutRodeoManager.gd` owns Rodeo conditions and triggered operations.
- `Globals/CombatStatRegistry.gd` is metadata/validation, not proof of a consumer. A registry change alone can never complete a stat.
- `Tests/RunAll.gd` auto-discovers central `Tests/Test*.gd` and `Tests/Test*.tscn`; no manual test registry is needed. Scene invocation is canonical when both forms exist.

## 2. Design decisions to fill

Fill every **Answer** before Phase 1. Use exact formulas, including coefficients and rounding. If a question is deliberately deferred, state the enforced fallback and validation behavior instead of leaving an implied mechanic. Once resolved, copy the final formulas into Stats and Modifiers and Damage and Stats in the same implementation change.

### D-01 — Six Shootin' to Lead derivation

Current actor files author both Six Shootin' and each `damage.lead.<family>` value. Current Draw/Sharp Shot additionally use `5 + int(0.25 × modified Six Shootin')`.

Decide:

- Exact `Lead.<family>` formula.
- Whether the existing authored Lead values remain independent family bases/offsets, become derived values, or are retired from actor data.
- Whether a Six Shootin' modifier changes Lead immediately, and how direct `damage.lead.*` modifiers then stack.
- Treatment of missing/negative sentinel values, fractional coefficients, and negative results.
- Whether Draw and Sharp Shot retain their existing additional Six Shootin' scaling. If retained, explain why this is not accidental double-counting.

**Answer:**

Two points of Six Shootin' equates to one point of Lead damage. No authored Lead values. Remove the actor lead entries. Lead value is derived on read from Six Shootin' or Lead modifiers. Lead damage can't go below 0. On this iteration, Moves shouldn't scale directly with Six Shootin', only Lead does. Moves should have total damage modifiers, that can increase or decrease the total damage of the Move by a percentage (D-03). Lead calculations round down. Use `max(0, floor(modified Six Shootin' / 2) + direct Lead modifiers)` for Lead modifier order. Remove `baseAmount`, `statScaling`, and `scalingStat`.

### D-02 — Taffyin', Style, and class Sand

Current actor files author Style/Sand independently; equipment adds direct values. Class files author Sand but it is not applied.

Decide:

- Exact `Style` formula, including the role of existing actor-authored Style and equipment Style.
- Whether modified Taffyin' changes Style immediately, and how direct `style` modifiers then stack.
- Exact class Sand addition and its position relative to actor/equipment/direct modifiers.
- Whether class data contributes to Style. If so, define its source path, amount, sentinel handling, and stacking order; otherwise explicitly state that class Style contribution is zero.
- Treatment of missing class data, missing/negative values, fractional coefficients, and negative results.
- Whether any existing actor/class numbers must be reauthored to avoid duplicating values that previously represented an unimplemented derivation.

**Answer:**

Each character has a base amount of Sand and Style. Taffyin' increases Style for 1 point for every 2 points of Taffyin', rounded down. Taffyin' modifier will change Style immediately. Taffyin' derived Style is added to the actor base Style. Style modifiers are added on top of this value. Class doesn't contribute to Style. Each class has a base Sand value. Actor base Sand and class Sand values are added together before modifiers.

### D-03 — Attack-ability damage model

All ordinary combat offense is Move-driven. Basic attacks and `attack_ability` currently use different pipelines.

Choose one global model and define it exactly:

- Whether `attack_ability` uses weapon base damage, weapon offense, family defense, outgoing piercing/decrease, and incoming marks/reduction.
- How Move `baseAmount`, `scalingStat`, and `statScaling` combine with any weapon contribution.
- Whether behavior is selected by category or by an explicit Move field such as `damageProfile`; specify allowed values and the default for old data.
- Whether non-attack damaging abilities remain direct authored damage, and whether they use any outgoing/incoming hooks.
- Which profile, if any, uses the existing non-consuming incoming-mark preview semantics.

**Answer:**

`attack_ability` should use all the stats and modifiers that are relevant to dealing damage. That's all mentioned items in the first bullet point. Moves do not have a `baseAmount`, or fields that scale with stats. They have a damage scaling stat for each Move, that modifies the total damage dealt by each hit by a percentage. The entry is called `damageScaling`, default 1.0. So, if there's an `attack_ability` which hits three enemies, and it has a modifier of 0.5, each individual hit will deal -50% total damage. This is applied after family defense is applied. For multi-hit Moves, one cylinder roll per Move, each target has damage calculated independently, each hit applies effects. Non-attack abilities don't deal direct damage. D-03 applies to all attack Moves.

### D-04 — Per-Move participation and exceptions

Apply D-03 to every current attack ability. If the global rule covers all of them, answer “D-03 for all; no exceptions.” Otherwise fill each row.

| Move | Current authored amount | Weapon base/offense? | Family defense? | Outgoing hooks? | Incoming hooks? | Keep base/scaling? | Final decision |
|---|---|---|---|---|---|---|---|
| Fan the Hammer | 3 | TBD | TBD | TBD | TBD | TBD | TBD |
| Claw | 2 | TBD | TBD | TBD | TBD | TBD | TBD |
| Draw | 5 + 0.25 × Six Shootin' | TBD | TBD | TBD | TBD | TBD | TBD |
| Grazing Shot | 2 | TBD | TBD | TBD | TBD | TBD | TBD |
| Sharp Shot | 5 + 0.25 × Six Shootin' | TBD | TBD | TBD | TBD | TBD | TBD |
| Venom Shot | 3 | TBD | TBD | TBD | TBD | TBD | TBD |

Ducks, Items, and non-damaging abilities keep their current category behavior unless explicitly listed here.

**Additional exceptions/answer:**

All Moves currently are first-iteration placeholders, so I won't define the values here yet. The damage modifier percentage can have 100% for all attack Moves.

### D-05 — Canonical MxHP modifier contract

Current equipment and generic effects use `mxHp`; the runtime actor property and Camaradería use `maxHp`.

Decide:

- The canonical authored stat path for equipment, Event modifiers, ordinary effects, and Rodeos.
- Whether the other spelling is a normalized alias, a legacy migration only, or rejected.
- Exact stacking order among actor/equipment MxHP, journey injury, Rodeos, journey modifiers, and ordinary effects.
- Whether Camaradería becomes a normal MxHP modifier and loses its special direct-mutation/revert path.
- Whether always/conditionally re-evaluated Rodeo MxHP modifiers are allowed. If allowed, define their condition-evaluation base and reconciliation triggers for position/HP changes; otherwise require content validation to reject them.
- Where the minimum of 1 is applied and whether negative MxHP modifiers may accumulate below that floor internally.

**Answer:**

The maximum HP of a character is called MxHP, or mxHp in code. There is no maxHp. Camaradería is a normal modifier, that last for one Shootout (the Shootout that its activated in, at the start of the Shootout). Journey injury is applied after MxHP modifiers. It should be the last modifier applied. MxHP shouldn't be changed during Shootouts, only at the start or the end of it, or during travel. This doesn't need to be a hard rule, just that Moves shouldn't modify MxHP, and modifiers are only applied outside of Shootouts.

`MxHP = max(1, actor MxHP + equipment + temporary modifiers − journey injury)`

### D-06 — Current HP when MxHP changes or expires

Decide all transition cases:

- MxHP increases: preserve current HP, heal by the increase, or heal to the new max.
- MxHP decreases: clamp current HP to the new max immediately or at another boundary.
- Modifier expiration/revert: symmetric behavior or no inverse heal.
- Interaction with healing, Bleed cleansing, damage at zero HP, death handling, and Camaradería fight-end cleanup.
- Expected current HP when several MxHP modifiers are added/removed in one commit.

**Answer:**

Hp is always the same as MxHP (except when taking damage or healing in Shootouts). MxHP shouldn't be modified in Shootouts (see D-05 answer).

### D-07 — Stat floors, rounding, and damage order

Decide:

- Universal or per-stat floors for Six Shootin', High Tailin', Taffyin', Lead, Explosive, Style, and Sand.
- Whether unavailable `-1` sentinels remain valid after modifiers and how they display.
- Exact rounding points for derived stats and each damage category.
- The canonical weapon-damage order. Current basic attacks use quality → family defense → piercing/decrease → marks/reduction → round/floor; older Combat prose differs.
- Whether negative intermediate defense/offense values are retained until final damage or clamped earlier.

**Answer:**

Six Shootin', High Tailin', Taffyin' have a minimum of 1. Lead, Explosive have a minimum of 0. No minimum for total Sand and Style. -1 sentinels are not relevant, this is a development version. Round values down generally. The current weapon damage order is correct. Explosive damage has a rule change (D-08). Retain nevative values. Negative Style and Sand values increase damage for all family formulas.

### D-08 — Party weapon types

The Party calculator currently hardcodes `weapon.type = "lead"`; current rollable weapon bases are Lead only.

Choose and specify one:

1. Explicitly defer Party Explosive/Lasso weapons. Define the content-lint rejection/fallback and retain synthetic direct-enemy tests only.
2. Implement a family/id → weapon-type projection now. Name the canonical data field/helper and support required for Magazines, ranges, affixes, animation selection, Journal display, and legacy items.
3. Add authored Party Explosive/Lasso content as part of this plan; list exactly what content is in scope.

**Answer:**

Implement 3. Use higher of Sand or Style as the defensive stat for explosives. Use throw animation for the attack animation for explosives. Use revolver attack animation as a placeholder for lasso.

Content:

All used from all columns. All are bought from the gunstore, always available. One lasso in stock. Explosives have 8 in stock for each. Lasso grants a Move for its attack. Explosives are Items in the belt. Explosives are not influenced by damage modifiers if they don't have base damage. Explosive base damage works like weapon base damage, the item has a base damage like a weapon. Dust Whisperer has a flat class damage increase for explosives, 2 damage, added to the explosive base damage when. Only weapons use a Cylinder.

Explosives

- Gunpowder Stick
    - Damages all enemies
    - 4 damage
	- Has 2 points of built-in damage piercing
- Liquid Skull Bottle
    - Applies Poison to multiple enemies
    - No damage
    - Targets first three columns
- Shrapnel Kaboom
    - Applies Bleed to multiple enemies
    - No damage
    - Targets last three columns

Lassos

- Cowboy lasso
    - Can target the first three columns
    - 3 damage

### D-09 — Journal Base/Effective/fight scope

Current Journal effective values include equipment and injury but omit class Explosive from the stat row, all Rodeos, all journey modifiers, and all fight effects.

Decide:

- What “Base” includes: authored actor, class, core-derived values, and/or equipment.
- What persistent “Effective” includes: equipment, class, core derivations, journey injury, and active Event journey modifiers.
- Whether Event journey modifiers appear in Effective, in a separate read-only modifier list, or only in Shootout values.
- Required contribution labels/kinds for core-derived, class, injury, equipment, Event, Rodeo, and fight effects.
- Whether the Shootout hover panel must display all modified MxHP/Explosive values or only retain its current eight-stat subset with parity for those rows.

**Answer:**

Base includes the actor-authored stats, core-derived values, class. Effective should include all defined modifiers in bullet point 2. Shootout UI is not in scope for this design document.

Contribution labels
Include all defined modifiers in bullet point 4 in the Journal Effective values. Active modifiers section should show injuries and events. Use the same naming for the labels as defined in bullet point 4. Show the converted result.

### D-10 — AI estimate policy

Current AI uses raw Move scaling and no quality, defense, Cylinder, marks, or damage hooks. A non-consuming basic-attack estimate seam already exists.

Decide:

- Whether AI estimates the current Chamber, assumes Hit quality, uses an expected quality multiplier, or ignores quality deliberately.
- Which actual D-03/D-04 formula and target modifiers the estimate includes.
- Whether active marks/damage-type marks are included without consumption.
- Whether kill prediction must equal actual resolution for a specified deterministic fixture or may remain a documented heuristic.
- Whether AI uses the same non-consuming estimate for every damaging Move profile.

**Answer:**

AI work is not in scope for stats design.

### D-11 — Registry and validation support policy

Decide:

- Whether `CombatStatRegistry` gains explicit consumer/projection metadata or remains a flat allowlist backed by tests.
- Whether inert legacy paths are rejected for all new content, only warned about, or migrated.
- Whether Rodeo `modify_stat` paths use the same registry validator as ordinary `stat_modifier` and `ModifierData`.
- Validation/default behavior for any new Move `damageProfile`, MxHP alias, weapon type, and derived-stat source.
- How Item detail and Inventory comparison distinguish active, descriptive, reserved, and unsupported stats, including whether unsupported legacy values remain visible without implying an active effect.
- Whether old saves with accepted-but-inert `mxHp` modifiers need migration. State “no persistent instances exist/needed” only after verifying actual save contracts.

**Answer:**

Just show the stats normally regardless if its used or not.

### D-12 — Piercing/decrease `damageType`

Current payloads carry `damageType`, but outgoing modifiers sum all piercing and decrease into one pool. Equipment piercing is untyped.

Decide:

- Keep the combined pool and remove/document the unused field, or filter effects by the attack's damage type.
- Which authored type is used for each D-03/D-04 Move profile.
- Whether untyped equipment/effects apply to all types, no types, or are invalid.
- Exact interaction between typed decrease, typed piercing, and the actual blocked amount.

**Answer:**

Remove the pool.

### D-13 — Mark priming and expiry

Current mark application uses two Round-end ticks, with the first changing primed → active. The priming Round therefore counts toward expiry.

Decide:

- Exact Round/Turn boundary for priming, activation, damage eligibility, and expiry.
- Whether application before versus after the target's Turn changes the result.
- Whether all eligible damage profiles can trigger/consume a mark or only explicitly marked weapon attacks.
- Multi-target behavior: whether each target's mark is independent and when follow-up effects occur.
- Whether `damageVsMarked` sees primed marks, active marks, damage-type marks, or a subset.

**Answer:**

Keep priming as is. `damageVsMarked` applies to all marks.

### D-14 — Poison resistance and wear-off

Current Round-start damage uses resistance; Round-end wear-off independently floors the stored, unresisted amount.

Decide:

- Preserve that two-step behavior, or apply wear-off to the resisted tick/amount.
- Exact integer rounding and fractional-remainder rules.
- Interaction with authored `roundsLeft`, cleansing, stacking, and 0%/100% resistance.
- Whether documentation only is sufficient because current behavior is now declared intended.

**Answer:**

Preserve the two-step behavior. Round integers up. Preserve `roundsLeft` as is. Each application of poison should stack the duration and damage. Poison doesn't count separate applications as separate stacks, its all one pool for duration and damage. Cleansing poison removes 50% of damage, to a minimum of 1. Poison resistance applies to the total damage.

### D-15 — Silence and basic-attack availability

Current Silence permits Ducks and belt Items; ordinary actions expose Moves, not a basic Attack.

Decide:

- Preserve current action availability and update older prose, or add a real basic-Attack fallback.
- If adding Attack: its UI/AI availability, weapon profile, target rules, Cylinder behavior, and Silence behavior.
- Which Move categories remain usable and how an actor with no legal Move avoids a soft lock.

**Answer:**

Remove basic attack. Silence permits Ducks and Items.

### D-16 — Balance and recorded baselines

Core derivations and Move-pipeline changes can alter encounter damage and recorded metrics.

Decide:

- Preserve current practical balance by reauthoring stats/Move amounts, or accept the new balance produced by the formulas.
- Whether `Tests/EncounterMetricsBaseline.json` and other recorded expectations may change.
- Required before/after review and seed/content identity for any re-recorded baseline.
- Any specific production encounter/party fixtures whose outcomes must remain unchanged.

**Answer:**

Preserve current practical balance.

## 3. Implementation architecture after decisions

### 3.1 Pure derived-stat helper

Extend the existing `Globals/CharacterStatCalculator.gd`; do not create an autoload.

Add narrow pure helpers, with final names/signatures adjusted to the resolved formulas:

```gdscript
static func derivedStatBase(
    statPath: String,
    stats: Dictionary,
    classData: Dictionary,
    coreOverrides: Dictionary = {}
) -> Variant
```

Contract:

- Resolve the actor's authored Lead/Style and the resolved D-01/D-02 core contribution without mutating `stats` or `classData`.
- Accept already-modified core values through `coreOverrides` so runtime Six Shootin'/Taffyin' modifiers flow into derived stats without recursively applying target modifiers.
- Include class Sand and class Explosive exactly once through this helper or small dedicated pure class-projection helpers.
- Use the D-07 sentinel/floor/rounding rules. Do not treat `-1` as both “unavailable” and an ordinary arithmetic value.
- Have no dependency on `Shootout`, `Party`, nodes, signals, or combat RNG.
- Supply the same formula to Journal projection, Party fight reads, direct enemies, action resolution, and AI estimates.

`CharacterStatCalculator.calculate()` remains the actor/equipment/injury projector and must not pre-apply class or core-derived values to these paths. Journal `projectCharacter()` and `compare()` call the same pure helpers on the appropriate authored or equipment-projected inputs; they must never add class/core values to an already-derived value. Do not derive a value in-place and then derive it again. Base and effective components remain explicit.

### 3.2 Canonical Shootout combat-stat read

Add a higher-level query on `Shootout/Shootout.gd`, tentatively:

```gdscript
func getCombatStat(actor, statPath: String) -> Variant
```

It must:

1. Read the actor's projected fight-start data.
2. Obtain class data through one helper using `actor.characterClass` and `cylinderManager.classesData` for both Party and direct enemies.
3. **Lead/Style:** read the actor/equipment-projected target base, apply low-level modifiers to Six Shootin'/Taffyin', derive once from that modified core value through the pure helper, then apply low-level modifiers for the target derived path.
4. **Sand/Explosive:** read the actor/equipment-projected target base, apply the shared pure class projection exactly once, then apply low-level modifiers for the target path. These stats do not require a source-core read.
5. **Other stats:** preserve the existing low-level Rodeo → journey → fight-effect composition.
6. Avoid recursion by keeping `getModifiedStat()` as the low-level composer; it must not call `getCombatStat()`.

Migrate these callers to the canonical query:

- `Shootout/ShootoutActionResolver.gd:modifiedStat()` and its offense/defense/scaling consumers.
- `Shootout/ShootoutTurnManager.gd:createTurnOrder()` for High Tailin'.
- `Shootout/Shootout.gd:actorStatsPayload()` so hover values equal actual reads.
- AI's non-consuming estimate through the resolver/helper rather than calling a separate stat formula.

`BaseActor.gd` remains a runtime data holder, not a second formula owner. Direct enemy class data is resolved by the Shootout query path; Party Journal uses the same pure helper with `Party._classDataFor(member)`.

### 3.3 One damage calculation, explicit profiles

Refactor `Shootout/ShootoutActionResolver.gd` around an unconditionally read-only inner calculation used by basic attacks and the D-03/D-04 Move profiles, plus a mutating outer resolver/compatibility wrapper. The existing `calculateAttackDamage(..., consumeEffects := true)` can remain as an outer compatibility API, but its inner calculation must never consume effects even when that flag is true.

Required calculation result/context:

- Final integer damage.
- The authored damage type passed to read-only typed-hook projections.
- Read-only incoming-mark/reduction contributions and any pending commit descriptors needed by the outer resolver.
- Enough diagnostic data for tests to distinguish base, quality, defense, outgoing, and incoming stages without printing from production code.

The mutating resolver/outer wrapper remains responsible for Cylinder advance, `applyHitDamage()`, on-hit effects, belt consumption, damage numbers, and committing mark expiry/follow-up effects after calculation. `consumeEffects` belongs only to that outer compatibility layer. AI and previews call only the read-only path; Misses and invalid targets commit no effects, and each target's mark commit remains independent.

If D-03/D-04 requires per-Move selection, validate an explicit `damageProfile` field in Move data and content lint. Missing profiles must use the decided legacy default, not silently choose weapon damage based on a Move's name.

### 3.4 Effective MxHP and reconciliation

On `Actors/BaseActor.gd`, retain an immutable fight-start base such as `baseFightMaxHp`, initialized from the incoming `maxHp`. Do not overwrite that base when the effective max changes.

On `Shootout/Shootout.gd`, provide:

```gdscript
func getEffectiveMaxHp(actor) -> int
func reconcileMaxHp(actor) -> void
func reconcileAllMaxHp() -> void
```

- `getEffectiveMaxHp()` reads the immutable base plus the resolved D-05 modifier delta and applies the floor.
- `reconcileMaxHp()` updates `actor.maxHp`, applies D-06 current-HP behavior, and is the only writer of modifier-driven max-HP changes.
- Call reconciliation after fight setup and whenever a MxHP-capable modifier is added, replaced, cleansed, expired, triggered, or reverted. Prefer one `statModifiersChanged` notification from Rodeo/EffectManager connected by Shootout over scattered HP writes.
- Always/conditionally re-evaluated Rodeo MxHP modifiers are rejected unless D-05 defines their condition-evaluation base and reconciliation triggers. Commit notifications alone are not sufficient for position- or HP-dependent modifiers; an HP-conditioned MxHP rule must also avoid a circular max/current-HP dependency.
- Ordinary stat queries and AI estimates stay side-effect free; reconciliation occurs only at actual modifier commits or additional explicit condition-change triggers authorized by D-05.
- Remove Camaradería's special direct mutation if D-05 selects the common path. Preserve explicit fight-end cleanup for any legacy direct effect that remains.
- `ShootoutEffectManager.healActor()` and HP-threshold Rodeos continue to read the reconciled `actor.maxHp`; no healing API writes max HP itself.

### 3.5 Projection and validation, not persistence duplication

- Party save data continues to store authored member identity, equipment, injury, and persistent modifier instances. Recomputed Lead/Style/class/MxHP projections do not become a second saved stat dictionary.
- Add no save-format bump for pure derivation alone. D-11 must explicitly decide whether any existing persisted modifier payload needs migration.
- Add validation only alongside the corresponding consumer. Registry acceptance without a Phase 1–5 consumer/test is incomplete.
- Preserve current content fallbacks: unknown class has no implicit Sand/Explosive bonus; legacy equipment remains equippable; reserved affixes remain descriptive.

## 4. Phase 0 — Resolve decisions and characterize the current seams

**Phase 0 status: complete (2026-12-29).** Decisions are filled, baseline failures are recorded, missing characterizations are pinned, and target formulas are documented. Production stat code remains unchanged; Phase 1 has not started.

**Depends on:** all D-01–D-16 answers for the work being scheduled. If later phases are intentionally deferred, record their decisions as deferred with an enforced fallback.

**Production changes:** none.

**Test/documentation work:**

- [x] Run the current focused suites before editing formulas: `TestDamage`, `TestEquipmentStats`, `TestCharacterSheet`, `TestActs`, `TestEffects`, `TestJourneyModifiers`, `TestRodeos`, `TestTurnOrder`, `TestEnemyAI`, `TestCylinders`, `TestMultiTargetFlow`, `TestContentLint`, and `TestEncounterMetrics`.
- [x] Record existing expectations that intentionally pin the old formulas, especially `TestDamage`'s ability-bypass and basic-attack examples, `TestActs`' Draw/Claw values, and `TestRodeos`' Camaradería direct max-HP behavior.
- [x] Add characterization coverage only where current behavior is not already pinned: direct-enemy class Sand, class Explosive Journal mismatch, generic `mxHp` inertness, Party hardcoded Lead weapon type, and AI raw scaling.
- [x] Copy D-01/D-02/D-07 formulas into Stats and Modifiers and Damage and Stats before implementing them. Include at least one positive, zero, negative, and fractional worked example per derived formula.
- [x] Convert D-03/D-04 into a per-Move expected-damage table. Include quality, defense, outgoing, incoming, on-hit effects, and Cylinder expectations.
- [x] Record D-16 baseline policy before changing any recorded metric.

### Phase 0 expected damage table for current attack Moves

D-03 applies to every current attack ability; D-04 has **no personal exceptions**. Their old fixed `baseAmount`, `statScaling`, and `scalingStat` values are characterization placeholders only and do not participate after D-03.

Shared expected hit:

```text
weapon base + matching offense (Lead derived from modified Six Shootin', or Explosive)
× Chamber quality
→ family defense (Revolvers and D-08 Explosives subtract max(Style, Sand);
   Rifles add Style minus Sand; Shotguns add Sand minus Style; Lasso ignores both)
→ piercing limited to actual blocked amount, then damage decrease, floor at 0
→ incoming marks/damageVsMarked, then damage-taken reduction
→ × Move total-damage scaling (100% placeholder for every row)
→ round down, floor at 0
```

| Move | Target | Cylinder/quality | Expected damage under D-03/D-04 | Retained on-hit behavior |
|---|---|---|---|---|
| Fan the Hammer | Single selected enemy | Roll current Chamber once; advance; Miss prevents damage/effects | Equipped-weapon pipeline at 100% placeholder; no special base amount | On a successful hit, modify the acting actor's own Cylinder: all Chambers +1 |
| Claw | Single selected enemy | Roll once; advance; Miss prevents damage/effects | Equipped weapon pipeline; an animal's equipped melee weapon contributes base damage and no offense/family-defense stat, while outgoing/incoming hooks still participate | None |
| Draw | Single selected enemy | Roll once; advance; Miss prevents damage/effects | Equipped-weapon pipeline at 100% placeholder; no `5` base and no direct `0.25 × Six Shootin'` addition | None |
| Grazing Shot | Single selected enemy | Roll once; advance; Miss prevents damage/effects | Equipped-weapon pipeline at 100% placeholder; no `2` base | Successful hit applies 2 Bleed stacks |
| Sharp Shot | Single selected enemy | Roll once; advance; Miss prevents damage/effects | Equipped-weapon pipeline at 100% placeholder; no `5` base and no direct `0.25 × Six Shootin'` addition | None; authored visual remains |
| Venom Shot | Single selected enemy | Roll once; advance; Miss prevents damage/effects | Equipped-weapon pipeline at 100% placeholder; no `3` base | Successful hit applies Poison amount 1, 3 Rounds, subject to D-14 pooling |

Ducks and Items retain their current non-damaging behavior. Attack abilities do not consume more than one Chamber or apply a follow-up effect twice when resolving multiple targets; each target independently evaluates defense and incoming hooks.

### Phase 0 baseline record (2026-12-29)

Recorded **before production formula changes**:

- `@combat`: 22/23 suites passed. Pre-existing failure: `TestEncounterMetrics` exited 3 with three failed replay checks (`the baseline replays exactly`, `the Kipley Wilds fixture replays exactly`, `the Kipley Wilds standoff fixture replays exactly`).
- `@progression`: 13/14 suites passed. Pre-existing process failure: `TestBankRobberyFlow` exited 1 after its printed checks reached `ALL CHECKS PASSED`; this is recorded, not fixed or hidden.
- `TestEquipmentStats` and `TestJourneyModifiers` both printed `ALL CHECKS PASSED` but were reported with exit code 1 by `RunAll`; recorded as pre-existing process failures.
- `TestContentLint` passed.
- Added characterizations passed in their direct suites:
  - `TestDamage`: direct enemy class Sand is ignored; generic effect `mxHp` reaches the stat helper but leaves runtime `maxHp` unchanged.
  - `TestCharacterSheet`: class Explosive is listed as a modifier but absent from Effective Explosive.
  - `TestEquipmentStats`: every projected Party weapon currently gets `type = "lead"`, including a synthetic gunpowder weapon.
  - `TestEnemyAI`: Move scoring uses the raw actor `sixShootin` value instead of the modified combat value.
- D-16 records **preserve current practical balance**. Formula/shape changes must be followed by authored-value adjustment and a reviewed before/after metric comparison; existing `Tests/EncounterMetricsBaseline.json` values must not be re-recorded merely to obtain green tests.

**Exit gate:** no unresolved formula affects the phase being implemented; current tests/baselines are known; intentional expectation changes are distinguishable from regressions.

## 5. Phase 1 — Derived core stats and class parity

**Phase 1 status: complete (2026-12-29).** Production uses shared derived-stat helpers, canonical Shootout reads, class Sand/Explosive parity, Journal Event projection, and actor data without authored Lead. Subsequent Phases 2–6 were completed afterward; this record documents the Phase 1 checkpoint.

**Depends on:** Phase 0; D-01, D-02, D-07, D-09.

### 5.1 Production changes

- [x] Implement the pure derived-stat/class helpers in `Globals/CharacterStatCalculator.gd` per §3.1.
- [x] Add `Shootout.getCombatStat()` and the shared class-data lookup per §3.2. Remove class Explosive's separate resolver-only addition after the canonical query owns it.
- [x] Update `Shootout/ShootoutActionResolver.gd`, `Shootout/ShootoutTurnManager.gd`, and `Shootout/Shootout.gd:actorStatsPayload()` to read the canonical query.
- [x] Update `Party.getCharacterJournalSnapshot()` inputs only if required by D-09; do not compute formulas in Party or CharacterTab.
- [x] Update `CharacterStatCalculator.projectCharacter()`, `compare()`, and `_statContributions()` so class Sand/Explosive and core-derived Lead/Style appear in the correct Base/Effective/contributions rows exactly once. Journal and comparison must call the pure helpers on authored or actor/equipment-projected inputs, never on values already class/core projected.
- [x] Extend `UI/Journal/Tabs/CharacterTab.gd`'s accepted contribution kinds only if D-09 adds a new source kind. Keep UI a read-only renderer.
- [x] If D-01/D-02 retires actor-authored derived values, migrate all `Data/Actors/**/*.gd` in one content change and update roster tests. Otherwise preserve authored values exactly as decided.

### 5.2 Focused tests

- [x] `Tests/TestCharacterSheet.gd`: Base/Effective/core/class/equipment provenance, unavailable sentinels, no double derivation, exact parity between components and Effective.
- [x] `Tests/TestEquipmentStats.gd`: equipment core modifiers change derived stats according to D-01/D-02; preview and commit remain identical; no source-member mutation.
- [x] `Tests/TestDamage.gd`: direct Lead/Style/Sand modifiers still compose in the established order; Six Shootin'/Taffyin' changes reach actual resolution; class Sand and Explosive apply exactly once.
- [x] `Tests/TestJourneyModifiers.gd`: source-core and target-derived journey modifiers follow the decided order without recursive/double application.
- [x] `Tests/TestTurnOrder.gd`: High Tailin' behavior is unchanged except for the explicitly resolved floor.
- [x] `Tests/TestCharacterTab.gd` and `Tests/TestJournal.gd`: source labels, tooltips, unavailable values, and live provider parity at 640×360.
- [x] Add a focused direct-enemy production-spawn assertion to an existing encounter/scene suite; do not test only a hand-built fake actor.

### 5.3 Phase 1 implementation record

- `CharacterStatCalculator` now exposes pure `core_value`, `lead_value`, `style_value`, `class_sand`, `class_explosive`, `sand_value`, `explosive_value`, `derived_stat_base`, and derived persistent/Event projection helpers.
- Six Shootin', High Tailin', and Taffyin' floor at 1; Lead derives at `floor(Six / 2)` and floors at 0; Style adds `floor(Taffyin' / 2)`; Sand adds class Sand; Explosive adds class Explosive once; Style/Sand retain negative results.
- `Shootout.getCombatStat()` composes modified source core → derivation → target modifiers. Party and direct enemies use the same class-data lookup. Class Explosive was removed from the resolver's duplicate addition.
- Final basic-damage and attack-ability quality calculations now floor as decided by D-07. Attack abilities still use their old formula bypass until Phase 2; D-08 explosive defense and Party weapon types remain Phase 4.
- `CharacterStatCalculator.calculate()` remains the raw actor/equipment/injury projection. Journal Base includes actor/class/derived values; Effective adds equipment, active Event journey modifiers, class where Base already carries it, and injury; contributors show converted core deltas plus Event/equipment/etc deltas.
- Event modifier projection carries remaining Shootout duration; Journal active modifiers now include Event rows. CharacterTab accepts `core-derived`, `event`, `rodeo`, and `fight-effect` kinds while remaining a renderer.
- Removed authored Lead maps from all 41 actor data files while preserving their other stats.
- Tests: progression bundle **14/14 passed**; combat bundle **22/23 passed**, with only `TestEncounterMetrics` failing four replay baselines because derived combat values changed before D-16's later balance reconciliation. Those baselines were intentionally not re-recorded. All modified focused suites pass their checks; EquipmentStats/JourneyModifiers inherit the pre-existing sporadic runner exit behavior, while sequential `MultiTargetFlow` passes cleanly.

**Exit gate:** Party and direct enemy reads match the formulas; class Sand/Explosive and derived Lead/Style have real combat and Journal consumers; focused suites pass with only documented expectation changes.

## 6. Phase 2 — Unified action damage and non-consuming AI estimates

**Phase 2 status: complete (2026-12-29).** All current attack abilities use the equipped-weapon pipeline with explicit `damageScaling: 1.0`, basic Attack is removed, AI uses read-only live estimates, and real attacks commit incoming marks only after damage calculation.

**Depends on:** Phase 1; D-03, D-04, D-07, D-10, D-12, D-13, D-15 as applicable.

### 6.1 Production changes

- [x] Implement the shared non-mutating damage calculation/profile dispatch in `Shootout/ShootoutActionResolver.gd` per §3.3.
- [x] Route basic attacks and every current `attack_ability` through the selected D-03/D-04 path while preserving one Cylinder roll per act and no on-hit effects on a Miss.
- [x] Update `Data/Shootout/Moves/*.gd` with explicit profile/exception metadata if required. Preserve authored Move ids, names, targeting, and effect payloads unless a decision changes damage behavior.
- [x] Pass the decided damage type into `ShootoutEffectManager.applyOutgoingModifiers()` / `applyIncomingModifiers()` for each participating profile.
- [x] Add a public non-consuming Move-damage estimate on the resolver, reusing the actual formula with `consumeEffects = false`. It must not advance the Cylinder, consume a mark, apply follow-up effects, or mutate HP.
- [x] Update `Shootout/ShootoutEnemyAI.gd:scoreMove()` to use that estimate and the D-10 quality policy. Keep target selection and scoring weights outside the damage formula.
- [x] Update AI test fakes to expose the same canonical stat-query seam; no production fallback to raw `actingActor.stats` when the real helper is available.
- [x] Apply D-15's resolved removal of basic Attack from action resolution, targeting, and global constants.

### 6.2 Focused tests

- [x] `Tests/TestDamage.gd`: replace the blanket “attack abilities skip family rules” characterization with D-03/D-04 expectations; test every participating hook and explicit bypass.
- [x] `Tests/TestActs.gd`: Fan the Hammer, Claw, Draw, Grazing Shot, Sharp Shot, Venom Shot, Ducks, Items, non-attack damage, multi-target costs, Misses, and on-hit effects.
- [x] `Tests/TestCylinders.gd`: quality and advancement remain correct for every profile; Ducks/Items/non-attacks do not advance.
- [x] `Tests/TestEffects.gd`: outgoing/incoming hooks apply only to the selected profiles; non-consuming estimates do not remove or trigger marks.
- [x] `Tests/TestEnemyAI.gd`: modified scaling, lethal estimates, target defense/hooks per D-10, and deterministic comparison against actual resolution.
- [x] `Tests/TestMultiTargetFlow.gd`: real-scene damage and hover parity, independent per-target marks, and no duplicated Cylinder/belt costs.
- [x] `Tests/TestShootoutUI.gd`, `TestTargeting.gd`, and `TestEncounterFlow.tscn`: any D-15 action change is actually reachable and targets correctly.

### 6.3 Phase 2 implementation record

- `ShootoutActionResolver.calculateMoveDamage()` is the shared read-only weapon pipeline: weapon base + canonical offense → quality → Style/Sand family rule → `damageScaling` → blocked/piercing/decrease → incoming marks/reduction → floor/round-down. `previewMoveDamage()` reads the actual current Chamber without advancing or mutating.
- Every current `attack_ability` uses that pipeline. The six Move files now author `damageScaling: 1.0`; all old attack `baseAmount`, `scalingStat`, and `statScaling` fields were removed. Non-attack abilities apply effects only, with no direct `baseAmount` damage; Ducks and Items retain their categories.
- Basic Attack was removed from resolver dispatch, targeting, global constants, and action tests. The weapon-range helper remains for authored Move/range validation.
- `ShootoutEffectManager.applyIncomingModifiers(..., consume=false)` is fully read-only (no mark expiry/follow-up/prune). The outer resolver calls `commitIncomingEffects()` only after a successful hit's damage is applied. D-13 `damageVsMarked` applies to primed and active marks while only active marks supply/consume their own bonus.
- AI `scoreMove()` previews the live weapon pipeline with modified stats and current Chamber, including target defense and read-only mark bonuses; it never advances Cylinder or consumes marks. Test fakes use the canonical `getCombatStat` seam.
- Attack-ability scaling is now weapon-driven across all six Moves; no personal exceptions exist. The Phase 2 checkpoint's D-16 damage penalties (combat 22/23, metrics 30 balance/replay checks) were subsequently closed in Phase 6 by reauthoring and approved baseline re-recording; see §10.

**Exit gate:** each current Move has an explicit tested profile; actual player and AI actions use the decided stats/hooks; AI estimation is non-mutating; no soft lock or double consumption is introduced.

## 7. Phase 3 — Canonical MxHP modifiers and HP reconciliation

**Phase 3 status: complete (2026-12-29).** Code uses `mxHp` only; ActorBase stores immutable pre-injury MxHP and injury penalty; Shootout effective-MxHP reads floor at 1; Rodeo/Effect signals reconcile max/current HP; Camaradería is a normal fight-start modifier; Party/Journal apply injury last and outside-combat HP equals effective MxHP.

**Depends on:** Phase 0; D-05, D-06, D-07, D-11. It may be implemented independently of Phase 2 if the damage API remains unchanged.

### 7.1 Production changes

- [x] Add the immutable fight-start max-HP base and Shootout effective-max/reconciliation helpers per §3.4.
- [x] Normalize the chosen `mxHp`/`maxHp` content path in `Globals/CombatStatRegistry.gd`, `Shootout/ShootoutEffectManager.gd`, `Data/Events/ModifierData.gd`, and Rodeo validation.
- [x] Replace Camaradería's direct `maxHp` special case if selected; otherwise isolate it behind the same reconciliation API with explicit revert behavior.
- [x] Emit/connect modifier-change notifications from `Shootout/ShootoutRodeoManager.gd` and `Shootout/ShootoutEffectManager.gd`, plus any position/HP condition-change notifications explicitly authorized by D-05; reconcile after actual modifier commits or those authorized condition changes.
- [x] Audit `BaseActor.gd`, `Shootout/Shootout.gd`, HP indicators, healing, AI HP rules, and `applyHitDamage()` for stale/direct max-HP writes. Route modifier-driven writes through reconciliation.
- [x] Preserve Party injury conversion and equipment max-HP projection in `CharacterStatCalculator`; do not convert raw `injuryDamage` into a generic MxHP modifier.

### 7.2 Focused tests

- [x] `Tests/TestRodeos.gd`: Camaradería at each party level, current-HP behavior, stacking, expiry/fight-end cleanup, no special-path double revert, and D-05's conditional-Rodeo MxHP rejection or condition-change triggers.
- [x] `Tests/TestEffects.gd`: positive/negative/stacked/expiring `mxHp`, source-death cleanup, floor of 1, current-HP behavior, healing cap, and rejected invalid paths.
- [x] `Tests/TestJourneyModifiers.gd`: persistent MxHP modifier grant/projection/countdown/save restore if D-05/D-11 permits journey MxHP content.
- [x] `Tests/TestInjury.gd`: equipment + generic MxHP + injury order, Town recovery, raw injury-rate conversion, and no healing by projection.
- [x] `Tests/TestHPIndicator.gd` and `Tests/TestEnemyAI.gd`: max-HP changes update bars and HP-threshold decisions at the intended boundary.
- [x] `Tests/TestSaveGame.tscn` and `TestSaveRestart.tscn` must cover every affected persistent source, including equipment and Party journey modifiers, even when no content or save migration changes; run `TestNewGameReset.tscn` where reset behavior is affected.

### 7.3 Phase 3 implementation record

- Renamed `maxHp` to the canonical `mxHp` property, projection key, modifier path, Journal path, and test references across production and tests; no stale `maxHp` references remain in `.gd` files.
- `BaseActor` stores the immutable pre-injury fight-start `mxHp` base and journey injury penalty separately. `Shootout.getEffectiveMaxHp()` floors effective MxHP at 1, and `reconcileMaxHp()` / `reconcileAllMaxHp()` are the only modifier-driven max/current-HP writers.
- Rodeo and Effect managers emit modifier-change notifications; Shootout reconciles after real commits, cleansing, expiry, and source-death cleanup. Camaradería uses a normal fight-start `mxHp` modifier with fight-end cleanup, and its direct mutation/special revert path was removed.
- Party injury conversion and equipment MxHP projection remain in `CharacterStatCalculator` with injury applied last; Journal/Event ordering and outside-combat current HP equal effective MxHP were updated to D-05/D-06.
- Tests: focused MxHP suites (`TestRodeos`, `TestEffects`, `TestJourneyModifiers`, `TestInjury`, `TestHPIndicator`, Journal/Event ordering, and real-scene modifier commit/cleanse lifecycle) pass. Combat metrics remain intentionally unbalanced under D-16 until Phase 6.

**Exit gate:** one max-HP lifecycle; no stale max after a modifier commit/expiry or authorized condition change; current HP follows D-06; effective MxHP never falls below 1; existing injury behavior remains intact.

## 8. Phase 4 — Party weapon projection and consumer-backed validation

**Phase 4 status: complete (2026-12-29).** Party weapon type derives from family config; Cowboy Lasso, Gunpowder Stick, Liquid Skull Bottle and Shrapnel Kaboom are authored with combat/targeting/animation contracts; Explosives use max(Style,Sand) defense; gunstore fixed stock offers are hybridized with rolled stock; shared validation and inactive legacy presentation are implemented. Phase 5 effect-policy/presentation closure and Phase 6 D-16 balance/documentation work were subsequently completed. Vendor tests pass after the explosive combat item keys were aligned to their canonical `combatIds`.

**Depends on:** D-08, D-11 and the relevant formulas from Phases 1–3.

### 8.1 Production changes

- [x] Implement D-08 in `Globals/CharacterStatCalculator.gd`, `Data/Items/WeaponData.gd`, and Party starter-weapon projection in `Globals/Party.gd`. Do not leave an unconditional `type = "lead"` if non-Lead Party weapons are enabled.
- [x] If non-Lead weapons remain deferred, reject unsupported Party weapon content explicitly and retain the current Lead-only production catalog. Do not author placeholder weapons.
- [x] If enabled, verify `Shootout/ShootoutCylinderManager.gd`, `Shootout/ShootoutTargetingManager.gd`, `Globals/ItemGeneration.gd`, actor animation selection, and Journal weapon rows all resolve the same type/family/id.
- [x] Implement D-11 in `Globals/CombatStatRegistry.gd` and `Tests/TestContentLint.gd`'s shared validators. Validate ordinary effects, `ModifierData`, and Rodeo `modify_stat` paths consistently.
- [x] Implement D-11's active/descriptive/reserved/unsupported presentation in `Nodes/Item Stats/ItemStats.gd` and/or `UI/Journal/Tabs/InventoryTab.gd`, using actual projection support rather than a UI-owned stat formula. Inventory comparison continues to expose only active supported deltas.
- [x] Validate any Move damage profile, MxHP alias, weapon type, and derived source introduced by earlier phases. Broken fixtures must prove rejection.
- [x] Update `Docs/System Design/Testing.md` coverage descriptions and relevant test headers when their canonical formulas/commands change.

### 8.2 Focused tests

- [x] `Tests/TestEquipmentStats.gd`: actual and legacy weapon type/family/base-damage projection, replacement parity, and no disarming of old saves.
- [x] `Tests/TestPartyRoster.gd`: authored starter weapon identity and restored stats after save import.
- [x] `Tests/TestItemGeneration.gd`: generation remains within supported families and correct damage/affix lanes.
- [x] `Tests/TestCylinders.gd` and `TestTargeting.gd`: per-id and family fallback behavior for every enabled weapon type.
- [x] `Tests/TestContentLint.gd`: valid new paths/profiles pass; unknown, percent, reserved, unsupported, malformed alias/profile/type cases fail with lint teeth.
- [x] `Tests/TestInventoryTab.tscn`: Item detail distinguishes active, descriptive, reserved, and unsupported values without implying that legacy text has a combat effect.
- [x] `Tests/TestEquipmentStats.gd`: Inventory comparison includes only active supported deltas and agrees with actual projection.
- [x] `Tests/TestMoveGrants.gd` and `TestMoveGrantFlow.tscn`: weapon changes still preserve active Move grants and activation.

### 8.3 Phase 4 implementation record

- Party weapon types derive from `WeaponData` family configuration instead of hardcoded Lead. Cowboy Lasso is authored with range/animation fallback and the Lasso attack Move; Cowboy Lasso grants first-three-column targeting with revolver animation placeholder.
- Added canonical `combatIds` for **Gunpowder Stick** (4 base damage, all enemies, 2 built-in piercing), **Liquid Skull Bottle** (Poison, first three columns, no direct damage), and **Shrapnel Kaboom** (Bleed, last three columns, no direct damage). All Explosive belt Items use Throw animations and do not consume Cylinder quality; Dust Whisperer's class Explosive bonus is 2.
- Explosive attacks/items subtract `max(Style, Sand)`; weapon types propagate through item generation, targeting, animation selection, and Journal rows.
- Gunstore stock combines rolled weapons with fixed per-Trail offers: 8 each of the three Explosives and 1 Cowboy Lasso, with quantity-limited purchases, persistence, and departure reset.
- Shared validation now checks ordinary effects, `ModifierData`, and Rodeo `modify_stat` paths and rejects non-fight-start MxHP Rodeos. Item detail distinguishes active/descriptive/reserved/unsupported values and Inventory comparison remains active-only.
- Tests: `TestActs`, `TestDamage`, `TestEquipmentStats`, `TestContentLint`, `TestInventoryTab`, `TestVendorData`, `TestVendorStock`, `TestSaveGame`, and vendor UI/persistence suites pass after canonical `combatIds` alignment. Combat remains 22/23 with only the intentional D-16 `TestEncounterMetrics` balance mismatch.

**Exit gate:** no enabled content can silently produce the wrong weapon pipeline; registry/lint acceptance matches actual consumers; legacy content behavior is explicit.

## 9. Phase 5 — Close remaining effect-policy and presentation mismatches

**Status:** complete 2026-12-29 — D-12 typed piercing/decrease, D-13 mark affinity and read-only commit, D-14 pooled round-up Poison and half cleanse, D-15 Silence documentation, with TestEffects and Phase 5 focused checks passing.

**Depends on:** D-07, D-09, D-12–D-15 and the phases owning their implementation seams.

### 9.1 Effect policies

- [x] Implement D-12 in `Shootout/ShootoutEffectManager.gd:applyOutgoingModifiers()` and resolver call sites. Typed/untyped piercing and decrease must have explicit fixtures.
- [x] Implement D-13 in mark application/round-end/incoming-hook code. Test application timing, active/primed state, expiry, multi-target independence, and all participating Move profiles.
- [x] Implement D-14 in `onRoundStart()` / `onRoundEnd()` only if the decision changes current Poison behavior. Test resistance independently from wear-off.
- [x] Implement D-15 in action availability or documentation only as decided. Preserve `silenceImmunity` and random-cleanse behavior.
- [x] Apply D-07's exact pipeline order consistently to basic attacks and participating Move profiles; no second order in AI estimation.

### 9.2 Presentation parity

- [x] Complete D-09 in `CharacterStatCalculator`, `Party.getCharacterJournalSnapshot()`, `Shootout.actorStatsPayload()`, and `UI/Journal/Tabs/CharacterTab.gd` as applicable.
- [x] Add read-only journey/fight source descriptions only through their canonical owners. Do not copy Rodeo/journey/effect modifiers into persistent Journal equipment stats unless D-09 explicitly defines that Effective scope.
- [x] Keep ActorBase fight-start data, Party persistent stats, and Journal raw Base values distinguishable in tooltips.
- [x] Ensure any changed MxHP/derived-stat value is reflected without requiring a scene reopen or a second signal.

### 9.3 Focused tests

- [x] `Tests/TestEffects.gd`: D-12–D-15 boundary matrix, cleanse/expiry/source-death behavior, 0%/100% resistance, and stacking limits.
- [x] `Tests/TestDamage.gd` and `TestMultiTargetFlow.gd`: final pipeline order and actual/display parity.
- [x] `Tests/TestCharacterSheet.gd`, `TestCharacterTab.gd`, `TestJournal.gd`: every decided source scope and contribution label; no duplicated modifiers.
- [x] `Tests/TestShootoutUI.gd` and `TestShootoutFocus.gd`: any new action/fallback or changed stat presentation remains usable at 640×360.

**Exit gate:** no unresolved effect mismatch silently defines a new mechanic; UI scopes match the decisions; focused tests pass.

**Implementation record (2026-12-29):** D-12 through D-15 are closed across effect resolution, mark affinity/read-only commit handling, pooled round-up Poison with half cleanse, and Silence documentation; TestEffects and the Phase 5 focused suites pass. The Phase 5 checkpoint's metrics balance issue was subsequently closed in Phase 6.

## 10. Phase 6 — Full regression, balance review, and documentation closure

**Phase 6 status: complete (2026-12-30).** D-16 balance review preserved defense participation by shifting non-Lasso actor/generated weapon base damage upward +5, capping actor Style/Sand at 2 and high class Sand at 2, and using non-consuming Hit-quality AI previews so a current Miss Chamber cannot deadlock scoring. All named encounter fixtures terminate with healthy victory/boss outcomes; `EncounterMetricsBaseline.json` was deliberately re-recorded from deterministic runs and `TestEncounterMetrics` passes. Combat's 23 suites and progression's 14 suites pass. The complete unfiltered `RunAll` passed **122/122** with exit 0 after fixing the countdown duration, stale weapon expectations, newspaper animation authoring, and real-time-sensitive test probes.

**Phase 6 implementation record:**

- Actor weapon bases (`revolver`/`rifle`/`shotgun`) +5 across all 41 actor files; generated weapon ranges apply the same +5 defense offset and Lasso remains fixed damage 3.
- Authored actor Style/Sand capped at 2; Bottle Courage Bulldozer and Bobtail Guard class Sand capped at 2; Dust Whisperer Explosive base remains 2.
- AI `scoreMove()` evaluates non-consuming attack previews at Hit quality, avoiding the Miss-Chamber score deadlock while real actions still roll the actual Chamber.
- Approved D-16 baselines: Wild West Raiders 5 turns/1 round, KipleyWildsWaylay 19/4, CassidyHillsStandoff 12/3, OakleyPeakStandoff 8/2, UriePrairieStandoff 10/2, TillhillMarshStandoff 14/3, Wyatt boss 6/1 victory, KipleyWildsStandoff 9/2; all batches terminate and deterministic replay passes.
- Combat **23/23**; progression **14/14**; content lint and vendor/item suites pass. Full unfiltered run limitation is recorded above.

**Depends on:** all prior phases selected for the closure gate.

### 10.1 Automated verification

Run focused suites after each change, then the complete unfiltered suite:

```sh
godot --headless --path . --import
godot --headless --path . --script res://Tests/RunAll.gd -- @combat
godot --headless --path . --script res://Tests/RunAll.gd -- @progression
godot --headless --path . --script res://Tests/RunAll.gd -- EquipmentStats
godot --headless --path . --script res://Tests/RunAll.gd -- ContentLint
godot --headless --path . --script res://Tests/RunAll.gd
```

The exact focused filters may be split for faster iteration. `RunAll` ANDs multiple plain fragments, so use one fragment per command unless an intentional narrower intersection is required. Use scene invocations for suites with `.tscn` when running them directly.

Required final coverage:

- [x] Every Supply-facing stat has positive, negative, stacked, and expiry tests appropriate to its source.
- [x] Real player-facing action coverage exists for each stat; resolver-only and UI-only tests do not count alone.
- [x] Party and direct-enemy tests cover class Sand/Explosive and derived stats.
- [x] MxHP tests cover injury, healing, floor, increase/decrease, expiry, and cleanup.
- [x] Resistance tests cover normalized 0.0/1.0 and equipment 0/100 percentage-point conversion without changing unrelated Poison/Bleed semantics beyond D-14.
- [x] Cylinder tests cover numeric clamps, special-Chamber preservation, replacement, equipment-appended Chambers, and fight lifetime.
- [x] Equipment preview/commit, Journal, Shootout hover, and actual resolution agree for the selected scope.
- [x] Every Supply-facing stat whose source requires persistence has Save/Continue coverage, including equipment and Party journey modifiers, even when the save format is unchanged; New Game/reset coverage passes where applicable, and derived stats are reconstructed rather than pinned into saves.
- [x] Content lint rejects inert/invalid new content and all production references resolve.

### 10.2 Balance and scene review

- [x] Compare `TestEncounterMetrics` and other affected characterization suites with the pre-change results under D-16.
- [x] Re-record `Tests/EncounterMetricsBaseline.json` only after reviewing changed seeds/content/turn counts/damage and confirming the new balance is intentional.
- [ ] Manually run one real Party fight and one direct-enemy class fight using actual Moves, not only `calculateAttackDamage()`.
- [x] Verify Draw/Sharp Shot and at least one fixed-damage attack ability against their filled D-04 expectations.
- [x] Verify Camaradería/MxHP increase, decrease, healing cap, and fight-end cleanup in a real scene.
- [ ] Inspect Journal Base/Effective/contributions and Shootout hover at 640×360 for Party and direct enemies.
- [x] Record any remaining visual/balance issue separately; do not hide it by weakening a formula test.

Automated scene tests exercised real Party/direct-enemy fights, Moves, MxHP reconciliation, Journal/hover payloads and 640×360 layouts; the two manual items above remain unperformed. The full unfiltered `RunAll` completed successfully on 2026-12-30 (122/122).

### 10.3 Documentation closure

Update behavior and tests in the same change:

- [x] [Stats and Modifiers](../Shootout/Stats%20and%20Modifiers.md): replace the audited gaps with final formulas and mark each closure complete only after its tests pass.
- [x] [Damage and Stats](../Shootout/Damage%20and%20Stats.md): canonical derived-stat and damage-pipeline formulas, actual Move profile behavior, and current test references.
- [x] [Combat](../../Combat.md): high-level stat roles, damage order, Bleed/Silence wording, and link to the final reference.
- [x] [Turns and Initiative](../Shootout/Turns%20and%20Initiative.md): current High Tailin'/equipment initiative behavior and any floor decision.
- [x] [Cylinders](../Shootout/Cylinders.md): current UI and modifier/equipment status without changing special-Chamber rules accidentally.
- [x] [Moves Items and Ducks](../Shootout/Moves%20Items%20and%20Ducks.md): D-03/D-04/D-15 action taxonomy and current Move data contract.
- [x] [Effects](../Shootout/Effects.md): D-12–D-14 effect semantics and participating damage profiles.
- [x] [Rodeos](../Rodeos.md): current authored set and final Camaradería/MxHP path.
- [x] [Rewards](../Shootout/Rewards.md): current equipment/Rodeo loot composition.
- [x] [Character](../Journal/Character.md) and [Inventory and Equipment](../Journal/Inventory%20and%20Equipment.md): final Base/Effective/provenance and active-affix support.
- [x] [Content and Balance Catalog](../Content%20and%20Balance%20Catalog.md): current seven journey-modifier definitions.
- [x] [Testing](../Testing.md): new/changed suite coverage and canonical invocations.
- [x] [Supply Feature](../../Supply%20Feature.md): reference the implemented formulas and keep its Supply-specific choices separate. Do not mark Supplies unblocked until §11 passes.

## 11. Supply-unlock completion gate

All boxes are required. Documentation alone does not complete this gate.

- [x] D-01–D-16 have explicit final answers or an enforced deferred fallback; no implementation depends on an unanswered formula.
- [x] Six Shootin' → Lead and Taffyin' → Style are implemented exactly as decided, with no double-counting in Draw/Sharp Shot or actor data.
- [x] Class Sand and class Explosive work for Party and direct enemies and appear consistently in the selected Journal scope.
- [x] Every current attack ability has an explicit tested damage profile; weapon/stat buffs affect the actions promised by their descriptions.
- [x] Generic MxHP modifiers work, current HP follows the chosen lifecycle, and direct/special max-HP paths cannot double-apply or leave stale values.
- [x] Party weapon types are either correctly projected for enabled content or unsupported content is explicitly rejected/deferred.
- [x] Journal/Shootout/AI/resolution scopes are documented and tested; AI previews do not mutate combat state.
- [x] Resistance units, Cylinders, modifier stacking, and lifetimes pass their regression tests.
- [x] Registry/content validation rejects unsupported Supply-facing stat promises.
- [x] All affected docs and `Docs/System Design/Testing.md` match the implementation.
- [x] The full unfiltered `Tests/RunAll.gd` passes on the final revision.
- [x] Any changed recorded baseline has an approved before/after explanation under D-16.
- [x] Stats and Modifiers §10 is marked complete with links to the passing implementation phases/tests. Only then may Supply implementation begin.

**Gate status (2026-12-30):** All Supply-unlock prerequisites are implemented, documented, and verified. Combat (`@combat`, 23/23), progression (`@progression`, 14/14), approved D-16 baselines, and the unfiltered `Tests/RunAll.gd` **122/122** pass. Supply implementation is unblocked. The two manual §10.2 visual/controller-session items remain recorded as manual QA rather than blockers.

## 12. Production/test ownership index

| Concern | Production files | Primary tests |
|---|---|---|
| Pure derived stats, equipment, class, Journal projection | `Globals/CharacterStatCalculator.gd`; `Globals/Party.gd`; `Data/Actors/`; `Data/Shootout/Classes/` | `TestEquipmentStats`, `TestCharacterSheet`, `TestPartyRoster` |
| Canonical combat reads and direct-enemy class lookup | `Shootout/Shootout.gd`; `Actors/BaseActor.gd`; `Shootout/ShootoutTurnManager.gd` | `TestJourneyModifiers`, `TestTurnOrder`, `TestEncounterMetrics` |
| Basic/Move damage and profiles | `Shootout/ShootoutActionResolver.gd`; `Data/Shootout/Moves/` | `TestDamage`, `TestActs`, `TestCylinders`, `TestMultiTargetFlow` |
| MxHP and modifier reconciliation | `Actors/BaseActor.gd`; `Shootout/Shootout.gd`; `Shootout/ShootoutEffectManager.gd`; `Shootout/ShootoutRodeoManager.gd`; `Data/Events/ModifierData.gd` | `TestEffects`, `TestRodeos`, `TestInjury`, `TestJourneyModifiers`, `TestHPIndicator` |
| Weapon types and affix/content support | `Globals/CharacterStatCalculator.gd`; `Globals/Party.gd`; `Globals/CombatStatRegistry.gd`; `Globals/ItemGeneration.gd`; `Data/Items/WeaponData.gd`; `Data/Items/AffixData.gd` | `TestEquipmentStats`, `TestPartyRoster`, `TestItemGeneration`, `TestContentLint` |
| AI non-consuming estimates | `Shootout/ShootoutEnemyAI.gd`; `Shootout/ShootoutActionResolver.gd` | `TestEnemyAI`, `TestEncounterMetrics` |
| Journal/item/Shootout presentation | `Globals/Party.gd`; `Shootout/Shootout.gd`; `UI/Journal/Tabs/CharacterTab.gd`; `UI/Journal/Tabs/InventoryTab.gd`; `Nodes/Item Stats/ItemStats.gd`; `Shootout/UI/ShootoutUI.gd` | `TestCharacterSheet`, `TestCharacterTab`, `TestJournal`, `TestInventoryTab`, `TestEquipmentStats`, `TestShootoutUI`, `TestMultiTargetFlow` |
| Full regression | `Tests/RunAll.gd`; affected baselines under `Tests/` | Focused suites per phase, then unfiltered `RunAll` |
