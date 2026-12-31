# Stats and Modifiers

**Status: canonical stat-design reconciliation; Phases 1–6 implementation closure complete (2026-12-29; full gate 2026-12-30).** Audited against the working tree on 2026-12-28; the detailed runtime audit below is historical. The unfiltered full suite passes 122/122 as recorded in Testing and the implementation plan.

This document is the central reference for character/combat stat definitions, actual consumers, modifier order, units, stacking, and lifetimes. The stat implementations must be closed according to §10 **before Supply implementation begins**. The Supply design must not invent its own interpretation of a core stat.

## 1. How to read this document

- **Design** means an intended rule stated in an existing design document. It is not evidence of implementation.
- **Runtime** means behavior verified in current GDScript, including whether the consumer is reachable in ordinary combat.
- **Gap** means the runtime does not provide the documented behavior, or two documented rules conflict. A gap is not a new design decision.
- **TBD** means an exact formula or policy still needs an explicit decision before implementation.
- **Supported registry path** means only that the shared generic modifier helper accepts and sums a path. It does not prove that a combat consumer reads that path.
- **Resolver-only** means a basic-attack calculation exists but ordinary player/AI Moves do not necessarily use it.

Existing specialized design documents remain the detailed source for their systems. This document consolidates their stat rules; it does not retract every other mechanic in them. Where an older “current state” section disagrees with the runtime audit below, the audit is the factual description of current code and the older text requires reconciliation.

The most important distinction is:

> **A displayed or modifiable value is not necessarily an effective combat value.**

> **Cylinder correction (implemented):** the **equipped weapon Magazine determines Cylinder length** (clamped 2–6), and equipment `cylinderIncrease` contributes a **Cylinder pattern** added to existing Chamber positions through `stats.cylinderPatterns`. Character/class entries beyond the weapon length are ignored; patterns never append or lengthen. Legacy scalar `stats.cylinderIncrease` item values remain valid/sellable/descriptive with no inferred pattern (D-01). See [Cylinder Length and Pattern Fix Plan](../Iterative/Cylinder%20Length%20and%20Pattern%20Fix%20Plan.md).

> **Historical audit notice:** Phases 1–6 are implemented as recorded at the top of this document. The detailed runtime-audit rows in §3–§9 retain the original pre-Phase-1 audit wording to document what changed and are **not** the current implementation for derived stats, attack-Move damage, `mxHp`, Explosive defense, new weapon/item content, inactive-stat presentation, or Phase 5 effect policies. Consult the resolved decisions below, the implementation plan, and updated tests for current behavior.

## Resolved target decisions (Phases 0–6 implemented)

D-01–D-16 are resolved in the [implementation plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md). **Phases 1–6 are implemented.** Phase 5 resolves typed piercing/decrease, pooled round-up Poison, mark affinity/commit timing, and Silence/basic-Attack policy. Phase 6 completed D-16 reauthoring, approved deterministic baselines, combat 23/23, progression 14/14, and unfiltered 122/122 verification. Historical notes in the runtime audit below describe pre-change behavior where noted.

### Core derivations

- **Six Shootin', High Tailin', Taffyin':** modified value is floored at 1.
- **Lead:** no actor authors a direct Lead base. Each Lead family is derived from the modified Six Shootin' value:

```text
Lead(family) = max(0, floor(modified Six Shootin' / 2) + direct Lead(family) modifiers)
```

- Positive/fractional: Six Shootin' 5 → `floor(2.5)` = 2 Lead.
- Exact: Six Shootin' 4 → 2 Lead.
- Zero: Six Shootin' 1 → `floor(0.5)` = 0 Lead.
- Negative direct modifier: derived Lead 2 plus direct Lead −3 → clamped to 0.
- Six Shootin' modifiers recalculate Lead immediately; no cached second value is authoritative.

- **Style:** actor Base Style plus Taffyin' contribution plus direct Style modifiers:

```text
Style = actor Base Style + floor(modified Taffyin' / 2) + direct Style modifiers
```

- Positive/fractional: Taffyin' 5 → +2 Style.
- Exact: Taffyin' 4 → +2 Style.
- Zero: Taffyin' 1 or 2 → +0 Style.
- Negative result: Base Style 2 + Taffyin' 1 contribution 0 + direct Style −3 → −1; negative defensive values are retained.

- **Sand:** actor Base Sand plus class Sand plus direct Sand modifiers; no character core stat derives Sand:

```text
Sand = actor Base Sand + class Sand + direct Sand modifiers
```

- Actor Base Sand and class Sand are separate additive sources.
- Class data does not add Style.
- Negative final Sand is retained; for example Base 1 + class 1 + direct −4 = −2.

### Attack abilities and Move scaling

- All current `attack_ability` Moves use the equipped-weapon pipeline: weapon base damage, matching Lead/Explosive rules, Chamber quality, target Style/Sand rules, outgoing piercing/decrease, and incoming marks/damage reduction. Lasso retains weapon-base-only offense and ignores target defensive stats.
- The Move percentage modifies the total damage of each hit. All current attack Moves use **100% as a balance placeholder**.
- Existing `baseAmount` offense and direct `scalingStat`/`statScaling` Six Shootin' scaling are retired for attack Moves. Ducks and Items are unchanged; future non-attack `ability` Moves do not deal direct `baseAmount` damage without a new decision.
- **Explosive defense (D-08):** Explosives now use `max(target Style, target Sand)` as their defensive subtraction, matching the Revolver high-defense choice. Lasso still ignores Style/Sand.
- Every current attack ability is **D-03 for all, no personal exception**; its specific targeting, Cylinder, and on-hit expectations are recorded in the implementation plan's Phase 0 table.

### MxHP, rounding, and resolved effect policy

- The canonical spelling is **`mxHp`**; no authored or runtime `maxHp` stat is retained. Equipment, journey modifiers, ordinary effects, and Rodeos use the same MxHP contract after migration.
- MxHP does not change during a Shootout. Camaradería is a normal modifier decided at Shootout start and lasts that Shootout. Outside Shootouts, current HP always equals effective MxHP except for actual Shootout damage/healing; journey injury applies last.
- Lead and Explosive are floored at 0. Six Shootin', High Tailin', and Taffyin' are floored at 1. Style and Sand may be negative. D-07 retains negative intermediate damage values during the order, floors outgoing damage at 0, and rounds values down generally.
- The stage order remains quality → family defense → piercing/decrease → incoming marks and reduction → Move total-damage scaling → final round-down/floor at 0. D-08 changes the Explosive family-defense rule. D-14 rounds Poison calculations up rather than using the general round-down rule.
- **Poison (D-14, implemented):** all applications pool into one stack; finite applications add duration, any unlimited application keeps the pool unlimited. Round-start damage is `ceil(amount × (1 − resistance))`; Round-end wear-off floors the stored amount at 65% and decrements rounds; cleansing removes half rounded up with minimum 1.
- **Piercing/decrease (D-12, implemented):** typed instances match only that attack damage type; untyped equipment/effects apply to all types. Built-in item piercing remains untyped bonus piercing.
- **Silence/basic attack target (D-15):** remove basic Attack. Silence continues to permit Ducks and Items.

## 2. Existing design sources and their authority

| Document | What it defines | Reconciliation note |
|---|---|---|
| [Combat](../../Combat.md) | High-level stat roles, Move/Cylinder concepts, effect stacking, class fantasy, and intended damage model | The broad design source; it explicitly allows implementation to lag |
| [Damage and Stats](Damage%20and%20Stats.md) | Core-to-derived-stat relationships, weapon-family defense rules, derivation ideas, and earlier current-state notes | Contains both the intended Lead/Style formulas and a later note that Lead currently bypasses Six Shootin'; do not read either passage alone as complete |
| [Turns and Initiative](Turns%20and%20Initiative.md) | Per-Round initiative roll, random tie-breaking, and turn lifecycle | Its pending item-modifier note is stale; equipment initiative is implemented |
| [Cylinders](Cylinders.md) | Magazines, Chamber quality, special Chambers, quality floors, and Cylinder replacement | Detailed Cylinder contracts remain here |
| [Moves Items and Ducks](Moves%20Items%20and%20Ducks.md) | Move categories, attack-ability behavior, items, Ducks, Silence, and loadouts | Ducks and Items remain usable under Silence; the older implication that a basic Attack is also available does not match the Move-only action panel |
| [Effects](Effects.md) | Bleed, Poison, marks, piercing/decrease, Taunt, Silence, healing, and stat effects | Generally current; individual older design statements in `Combat.md` conflict with the implemented Bleed/Poison rules |
| [Death Injury and Retreat](Death%20Injury%20and%20Retreat.md) | Persistent journey injury, max-HP recovery, injury-rate conversion, Vamoose, and Shootout expiry | Older text refers to unbuilt Camps and a different inventory-loss model; those are not current stat mechanics |
| [Rodeos](../Rodeos.md) | Rodeo trigger, target, condition, scaling, and operation model | Its claim that most Rodeos are not implemented is stale; the current authored set is in §8.3 |
| [Rewards](Rewards.md) | Loot tables, Rodeo loot modifiers, progression-band scope, and victory-only generation | Its statement that equipment loot affixes are not merged is stale |
| [Weapons and affixes](../../Weapons%20and%20affixes.md) | Affix names, rarity rolls, two-affix generation, current exclusions, and weapon-base authoring | Current exclusion list is more reliable than older affix-support summaries elsewhere |
| [Character](../Journal/Character.md) | The 18-row persistent character projection and contribution tooltips | It describes presentation, not a guarantee that every projected value has a combat consumer |
| [Inventory and Equipment](../Journal/Inventory%20and%20Equipment.md) | Equipment ownership, affix eligibility, item/stat presentation, and comparison rules | Its “Remaining combat gaps” and follow-up affix/Move claims are substantially stale |
| [Events Implementation Plan](../Iterative/Events%20Implementation%20Plan.md) | Party-owned journey modifiers, scope, Shootout duration, replacement, persistence, and fight projection | Authoritative for Event modifier lifecycle |
| [Supply Feature](../../Supply%20Feature.md) | Future Supply modifiers and their prerequisites | Must follow this document's core-stat closure contract rather than redefine core stats |

## 3. Stat catalog: design and runtime

### 3.1 Vitality and core stats

| Stat/path | Existing design definition | Current runtime derivation and consumer | Units, limits, and lifetime | Status/gap |
|---|---|---|---|---|
| **MxHP** — persistent `maxHp`; runtime actor `maxHp` | Maximum damage capacity. Base stats come from actor, equipment, and other modifiers; journey injury reduces effective MxHP after equipment, with a floor of 1 ([Damage and Stats](Damage%20and%20Stats.md); [Death Injury and Retreat](Death%20Injury%20and%20Retreat.md)) | `CharacterStatCalculator` computes `max(1, actor.baseMaxHp + equipment.mxHp - floor(injuryDamage / injuryRate))`. Fighters start at full effective HP. Rodeo direct `maxHp` changes work | Integer HP; effective minimum 1. Equipment persists while equipped; injury persists until an explicit recovery command; Rodeo MxHP lasts until fight end | Equipment/injury and direct Rodeo paths work. **Generic `stat_modifier` `mxHp` and journey `mxHp` have no max-HP consumer** |
| **Current HP** — actor `hp` | Current health; healing may not exceed current MxHP | Initialized to effective MxHP for the Shootout. Damage subtracts HP; instant/HoT healing caps at current `maxHp` | Integer; zero causes death handling. Current fight HP is not the persistent out-of-combat health model | Not a generic modifier stat. Keep `hp`, `maxHp`, equipment `mxHp`, and `injuryDamage` distinct |
| **Six Shootin'** — `stats.sixShootin` | “Lead damage”: base level determines Lead, with weapon/Rodeo/item modifiers ([Combat](../../Combat.md) lines 21–25, 88–115; [Damage and Stats](Damage%20and%20Stats.md) lines 19–39) | Actor + equipment + shared modifiers. It is displayed and used by `Draw` and `Sharp Shot`: `5 + int(0.25 × modified Six Shootin')`. **It is not added to `damage.lead.*` or basic weapon damage** | Flat integer source; the Move scaling truncates to an integer before Chamber quality. Equipment lasts while equipped; fight modifiers use their source lifetime | **Partially implemented:** real authored Move consumer exists, but the documented Lead derivation does not |
| **High Tailin'** — `stats.highTailin` | Base initiative, influenced by random roll, Rodeos, and items; equal initiative is random ([Turns and Initiative](Turns%20and%20Initiative.md)) | Shared modified High Tailin' + equipment `initiative` + random integer 0–4; descending order with a random tiebreak. Rebuilt each Round | Flat integer turn-order score; no universal stat floor. Per-Round reroll, not a saved stat | Implemented in the live turn manager. It does not control Overworld wagon speed |
| **Taffyin'** — `stats.taffyin` | “Style defense”: Style derives from equipment and Taffyin' ([Combat](../../Combat.md) lines 111–115; [Damage and Stats](Damage%20and%20Stats.md) lines 19–38) | Actor + equipment + shared modifiers; displayed and accepted by generic modifier helpers. **No authored Move/Item and no attack/defense formula consumes it** | Flat integer; source-defined lifetime | **Projection/display only in current gameplay.** The intended Style derivation is absent |
| **Initiative affix** — `stats.initiative` | Item modifier to turn order, distinct from the excluded `turnOrder` affix ([Weapons and affixes](../../Weapons%20and%20affixes.md)) | Added directly after shared High Tailin' and before the random 0–4 roll | Flat integer, while equipped; no separate duration | Implemented. It is not High Tailin' itself and is not a generic shared-modifier path |

Runtime references: `Globals/CharacterStatCalculator.gd:51–108,484–528`; `Shootout/ShootoutActionResolver.gd:74–115,178–191`; `Shootout/ShootoutTurnManager.gd:35–78`; `Data/Shootout/Moves/Draw.gd:4–11`; `Data/Shootout/Moves/SharpShot.gd:4–10`; `Shootout/ShootoutRodeoManager.gd:269–311`.

### 3.2 Offense and weapon stats

| Stat/path | Existing design definition | Current runtime derivation and consumer | Units, limits, and lifetime | Status/gap |
|---|---|---|---|---|
| **Weapon base damage** — `weapon.baseDamage` | Starting damage from the held weapon, before offensive stats and quality ([Combat](../../Combat.md) lines 119–129) | For an equipped Party weapon: rolled `weapon.baseDamage + stats[<family>Damage]`. The family affix is added here, not to `stats.damage.lead.*`. Used only by the basic weapon-attack formula | Flat integer; tied to equipped weapon | Implemented in basic attack resolution. Attack abilities use their own `baseAmount` instead |
| **Lead** — `stats.damage.lead.revolver`, `.rifle`, `.shotgun` | Derived from Six Shootin' plus weapon/item/Rodeo modifiers; each weapon family reads its own Lead value | Actor Lead + shared modifiers. Basic attacks read `weapon.baseDamage + modified Lead.<family>`. Current equipment family-damage affixes increase weapon base damage rather than these Lead paths | Flat integer; no universal pre-damage floor; final damage floors at 0 | Direct Lead modifiers work in the basic attack resolver. **Six Shootin' is not part of Lead, and ordinary attack Moves do not read Lead** |
| **Explosive** — `stats.damage.explosive.gunpowder`, `.liquid`, `.shrapnel` | Class base plus item/Rodeo modifiers | Party projection applies matching equipment with sentinel handling: the first nonzero contribution replaces a negative actor value; later contributions add. Basic attack resolution separately adds class `explosiveBase`, then shared modifiers | Flat integer; class base applies to a basic attack; other sources use their own lifetime | Basic-attack path exists. **Class Explosive is not included in the Journal's effective value even though the persistent modifier list describes a class bonus; ordinary attack Moves do not read Explosive** |
| **Lasso** — displayed `stats.damage.lasso` | Weapon base damage only; no character-stat modification ([Combat](../../Combat.md) line 110) | Basic attack explicitly contributes zero offense, then applies the Lasso Style/Sand bypass rule. `damage_type_mark: "lasso"` is supported separately | Lasso itself deals weapon-based integer damage | Current basic-attack behavior matches the no-offense-stat design. The `lassoDamage` affix is intentionally excluded and has no mechanic |
| **Melee** | Animals use melee Moves; no separate character-derived melee stat is defined | Basic attack uses zero offense; non-attack Moves can deal their authored `baseAmount`; attack abilities use their own amount/scaling | Depends on the Move category; final damage is an integer | There is no general melee stat. Do not infer one from `weapon.baseDamage` |
| **Damage versus marked** — `stats.damageVsMarked` | Affix increasing damage against marked targets | Added once by the incoming-damage hook when the target has an active primed mark or a matching damage-type mark | Flat integer; while equipped; only in paths using the damage-effect hook | Implemented in the basic attack resolver; ordinary attack abilities bypass this hook |

Runtime references: `Globals/CharacterStatCalculator.gd:51–108,114–138`; `Actors/BaseActor.gd:81–88`; `Shootout/ShootoutActionResolver.gd:178–276`; `Shootout/ShootoutEffectManager.gd:475–506`.

### 3.3 Defense and resistances

| Stat/path | Existing design definition | Current runtime derivation and consumer | Units, limits, and lifetime | Status/gap |
|---|---|---|---|---|
| **Style** — actor `stats.defense.style`; shared modifier path `style` | Equipment + Taffyin'. Revolvers subtract the higher of Style/Sand; Rifles add Style; Shotguns subtract Style ([Damage and Stats](Damage%20and%20Stats.md) lines 23–38) | Actor/equipment Style + shared modifiers. Read only by the basic weapon-family defense formula | Flat integer defense; final damage floors at 0 | Equipment/direct modifiers work in basic attacks. **Taffyin' is absent and ordinary attack abilities bypass Style** |
| **Sand** — actor `stats.defense.sand`; shared modifier path `sand` | Equipment + class. Revolvers subtract the higher defense; Rifles subtract Sand; Shotguns add Sand | Actor/equipment Sand + shared modifiers. **Authored class `defense.sand` is never added** | Flat integer defense; final damage floors at 0 | Direct modifiers work in basic attacks. **Class Sand and attack-ability integration are missing** |
| **Bleed resistance** — `stats.resistances.bleed` | Percentage reduction to negative-effect potency ([Effects](Effects.md) lines 20–33) | Reduces Bleed tick damage after combining stacks: `round(baseBleedDamage × (1 - resistance))` | Normalized `0.0–1.0`, displayed as 0–100%; equipment converts percentage points with `/100`; tick read clamps to 0–1 | Implemented for Bleed ticks. Does not reduce direct attack damage |
| **Poison resistance** — `stats.resistances.poison` | Same negative-effect potency model | Reduces each Poison stack's Round-start tick: `round(amount × (1 - resistance))` | Normalized `0.0–1.0`; same equipment conversion and final clamp | Implemented for Poison ticks |
| **Negative-effect potency reduction** — equipment `negativeEffectPotencyReduction` | Affix reducing Bleed/Poison potency | Adds the same percentage-point contribution to both resistance paths before conversion to normalized storage | Whole percentage points on items, normalized fraction in combat; while equipped | Implemented. It does not change effect duration |
| **Damage piercing** — equipment `damagePiercing`; timed `piercing` effects | Reclaim damage blocked by a defensive damage type, never more than was actually blocked ([Damage and Stats](Damage%20and%20Stats.md) lines 41–53) | Equipment + timed instances add to one pool; `min(piercing, blocked)` is added back after Style/Sand | Flat integer; timed effects expire at the target actor's Turn end; maximum four stored effect instances | Implemented for basic attacks. Authored `damageType` is currently ignored by the combined pool |
| **Damage decrease** — timed `decrease` effects | Reduce outgoing damage against a defensive damage type | Flat subtraction after piercing and before incoming marks/reduction | Flat integer; target's Turn end; maximum four instances | Implemented for basic attacks. Its `damageType` is also not read |
| **Damage taken reduction** — equipment and Taunt payload | Affixes reduce incoming damage generally or while Taunting | `tauntReduction + equipmentReduction + equipmentTauntingReduction`, then multiply damage by `1 - clamp(totalPercent / 100, 0, 0.9)` | Whole percent; additive within this lane; effective reduction capped at 90% | Implemented only in the incoming-damage hook used by basic attacks |
| **Taunting heal** — equipment `mxHpHealTauntingPerTurn`; Taunt `mxHpHealPerTurn` | Heal MxHP/HP while Taunting | Sums equipment + active Taunt payload, then heals at the caster's Turn start before HoT/Bleed | Flat HP per Turn; requires active Taunt; capped at current MxHP | Implemented; the name “MxHp healed” means current HP restoration, not a max-HP increase |

Runtime references: `Globals/CharacterStatCalculator.gd:51–138`; `Shootout/ShootoutActionResolver.gd:216–276`; `Shootout/ShootoutEffectManager.gd:294–321,421–506,572–607`.

### 3.4 Combat resources and non-combat stat-like fields

| Field | Existing design definition | Current runtime behavior | Lifetime/limits/status |
|---|---|---|---|
| **Cylinder / Chambers** | Weapon Magazine determines the 2–6 Cylinder length; character/class Magazines contribute within that length; `cylinderIncrease` supplies a pattern added to existing Chamber positions, not extra length; numeric values clamp 0–3; quality is Miss/Graze/Hit/Critical at 0/50/100/150% ([Cylinders](Cylinders.md)) | Built at actor registration. Special-Chamber priority is weapon > class > character. Equipped patterns collect into `stats.cylinderPatterns` and add at overlapping indices; ordinary Cylinder modifiers re-derive and replace the previous modifier after the pattern base | Weapon Magazine alone determines length; no usable weapon Magazine falls back to `[2,2,2,2]`. Character/class overflow is silently truncated (D-03); legacy scalar `cylinderIncrease` is inactive (D-01) |
| **Belt space** — `beltSpace` | Class base plus Belt equipment caps the Items brought to combat | Projected by `CharacterStatCalculator`; direct enemies can use class data. Move grant cap is separately four | Integer; equipment lasts while equipped. Missing class data may use the legacy uncapped fallback, not a claimed unlimited design |
| **Position immunity** — class `positionImmune` | Certain class identity prevents forced movement | Rejects `disrupt_position`; occupancy-aware ordinary movement is otherwise clamped to columns 1–4 | Fight/class property; not an equipment affix |
| **Silence immunity** — equipment flag | Prevents Silence application | Refused before a Silence effect is stored | While equipped; positive flag only |
| **Overworld speed** | Rewards design mentions progression increasing Stagecoach speed; Supply design separately plans wagon damage | Current player actor uses a base movement speed of 350 without a general character-stat modifier pipeline | Not a Shootout stat and not High Tailin'. Supply needs its own canonical projection |
| **MxEN / turnOrder / lootGems / liquidSkullDuration / poisonAffliction / bleedAffliction / negativeEffectDurationReduction / lassoDamage** | Legacy affix backlog | Excluded from new generation/vendor stock; old items retain text, price, and save validity but no inferred mechanic | Reserved, not implemented. Do not enable these for Supplies without a separately decided system |

Runtime references: `Shootout/ShootoutCylinderManager.gd:51–83,113–218`; `Globals/CombatLoadoutProjector.gd:20–71`; `Shootout/ShootoutEffectManager.gd:63–142,456–458`; `Globals/CombatStatRegistry.gd:77–100`; `Actors/Overworld/PlayerOverworldActor.gd:1–12`.

## 4. Canonical calculation models

### 4.1 Persistent character projection

For Party members and Party enemies projected through `CharacterStatCalculator`:

```text
maxHp = max(1, max(1, actorBaseMaxHp + equipment.mxHp) - floor(injuryDamage / injuryRate))
core = actor core value + equipment's flat core contributions
Lead = actor Lead value + shared modifiers; weapon-family affixes do not add here
projected Explosive = actor Explosive; for each matching nonzero equipment amount:
                      next = amount if current < 0 else current + amount
basic-attack Explosive offense = projected Explosive + class.explosiveBase + shared modifiers
Style/Sand = actor/equipment defense value + equipment's flat contribution
resistance = source resistance + equipment contribution, converted to 0.0–1.0 for combat
beltSpace = class.beltSpace + equipped Belt.beltSpace
weapon.baseDamage = rolled weapon damage + matching equipped-weapon familyDamage affix
weapon.type = "lead" in the current Party calculator
```

The resistance line is **not** an early clamp: the current combat read clamps at tick time. Off-Trail projections can inject `applyAttrition: false` to ignore accumulated injury without deleting it. Class `explosiveBase` is not applied by the Party calculator; the basic attack resolver adds it separately, while the Journal's class-modifier description can therefore disagree with the effective row. Current rollable `WeaponData` contains Revolver/Rifle/Shotgun bases, but the calculator's hardcoded `lead` weapon type must be revisited before Party Explosive/Lasso weapons are enabled. Source: `Globals/CharacterStatCalculator.gd:51–108,114–186,355–390`; `Shootout/ShootoutActionResolver.gd:205–235`; `Data/Items/WeaponData.gd:31–78`.

Direct enemy nodes read their actor data, class Magazine, weapon, and selected class fields. There is no automatic whole-class stat merge equivalent to the Party calculator.

### 4.2 Shared fight-stat modifier order

`Shootout.getModifiedStat()` currently computes:

```text
M(actor, statPath) = actor's supplied base value
                   + conditional/always Rodeo modifiers
                   + triggered Rodeo modifiers
                   + matching Party journey modifiers
                   + matching per-fight stat_modifier effects
```

Source: `Shootout/Shootout.gd:775–785`; `Shootout/ShootoutRodeoManager.gd:354–372`; `Shootout/EventModifierProjector.gd:8–24`; `Shootout/ShootoutEffectManager.gd:391–400`.

This helper does not itself derive Six Shootin' → Lead, Taffyin' → Style, class Sand, or max HP. A caller can also accidentally pass a different base path from the one used for display.

### 4.3 Current basic weapon attack

For a basic attack that reaches `calculateAttackDamage()`:

```text
base = weapon.baseDamage + M(offensiveStat)
preDefense = base × chamberMultiplier
afterFamily = preDefense + family Style/Sand adjustment
blocked = max(0, preDefense - afterFamily)
afterOutgoing = max(0, afterFamily + min(piercing, blocked) - decrease)
afterIncoming = afterOutgoing + mark bonuses + damageVsMarked when eligible
afterIncoming = afterIncoming × (1 - clamp(totalDamageReduction / 100, 0, 0.9))
damage = max(0, round(afterIncoming))
```

Family rules:

| Family | Offensive path | Defense rule |
|---|---|---|
| Revolver | `damage.lead.revolver` | Subtract `max(Style, Sand)` |
| Rifle | `damage.lead.rifle` | Add Style, subtract Sand |
| Shotgun | `damage.lead.shotgun` | Subtract Style, add Sand |
| Gunpowder | `damage.explosive.gunpowder` | None |
| Liquid Skull | `damage.explosive.liquid` | None |
| Shrapnel | `damage.explosive.shrapnel` | None |
| Lasso | 0 | None |
| Melee/unknown | 0 | None |

Chamber multipliers are 0.0, 0.5, 1.0, and 1.5 for Miss/Graze/Hit/Critical. Misses skip on-hit effects but advance the Cylinder. Source: `Shootout/ShootoutActionResolver.gd:51–69,178–276`; `Shootout/ShootoutCylinderManager.gd:10–24`.

### 4.4 Current Move and Item damage

These are distinct formulas, not variants of §4.3:

| Action | Current damage/stat formula | Stats/effects that do or do not apply |
|---|---|---|
| **Attack ability** | `amount = baseAmount + int(statScaling × M(scalingStat))` when scaling is authored; `damage = max(0, round(amount × chamberMultiplier))` | Uses Cylinder quality and authored on-hit effects. Does **not** read or consume incoming marks, and does not use weapon base damage, Lead/Explosive offense, Style/Sand, piercing/decrease, `damageVsMarked`, or damage-taken reduction |
| **Non-attack ability** | `baseAmount + int(statScaling × M(scalingStat))` when authored | No Cylinder quality; direct authored effects still apply. No current authored non-attack Move uses stat scaling |
| **Duck** | No direct damage | Authored effects only; never advances the Cylinder |
| **Item** | Instant/HoT healing and authored effects | No current Item uses stat scaling or the basic weapon-damage formula |

Source: `Shootout/ShootoutActionResolver.gd:74–140,303–310,340–348`.

**Reachability caveat:** ordinary combat currently offers Moves, Items, and Reposition/Flee; enemy AI scores Moves/Items/Reposition. The basic `Attack` resolver remains a compatibility/test seam. Therefore a stat that only affects §4.3 must not be described as affecting all ordinary combat attacks. Sources: `Shootout/UI/ShootoutUI.gd:310–349`; `Shootout/ShootoutEnemyAI.gd:155–188,244–268`.

### 4.5 Initiative

Every Round, for each living registered actor:

```text
initiative = int(M(highTailin)) + int(stats.initiative) + randomInteger(0, 4)
sort descending; equal initiative uses that Round's random tiebreak
```

The random roll and tiebreak use the Shootout combat RNG seam when available. High Tailin' is not wagon speed and `initiative` is not the removed `turnOrder` stat. Source: `Shootout/ShootoutTurnManager.gd:35–78`.

### 4.6 Cylinder

```text
length = clamp(weapon Magazine length, 2, 6)  # character/class entries beyond length are ignored
for each index < length:
  numeric = weapon[index] + class[index if present] + character[index if present]
          + sum(cylinderIncrease patterns[index if present])
  special = weapon special > class special > character special (numeric ignored)
  base Chamber = special if present else clamp(numeric, 0, 3)
ordinary modified Chamber = clamp(base numeric + modifier.amount, 0, 3) for selected indices
hitQuality = max(numeric Chamber, applicable always-on Rodeo quality floor)
```

No weapon Magazine data falls back to `[2,2,2,2]` (length 4). `cylinderIncrease` patterns may be shorter or longer than the weapon Cylinder; only their overlapping indices contribute, and they never extend the Cylinder length. Ordinary modifiers do not change Reload/Jammed. Attack abilities advance; other actions do not. **Implemented:** `ShootoutCylinderManager.buildCylinder()` uses this contract, `CharacterStatCalculator` projects item `cylinderIncrease` patterns into `stats.cylinderPatterns` (never a scalar stat), and legacy scalar item values stay descriptive/inactive.

### 4.7 Bleed/Poison resistance

```text
bleedBase = floor(totalBleedStacks / 2)
bleedDamage = round(bleedBase × (1 - clamp(bleedResistance, 0, 1)))
poisonDamage = round(stack.amount × (1 - clamp(poisonResistance, 0, 1)))
```

Equipment authors whole percentage points and the calculator divides by 100. Other authored actor fractions are already normalized. A modifier value of `1` must never be assumed to mean +1% without an explicit conversion contract.

### 4.8 Loot modifiers

```text
money = round((baseMoney + Rodeo flat money) × Rodeo money multiplier × (1 + equipment lootGold / 100))
itemRollBonus = max(0, int(rodeoLoot.get("rollsPercent", 0)) + equipment lootItems)
finalRolls = baseRolls + floor(baseRolls × itemRollBonus / 100)
resourceAmount = round((baseResource + Rodeo flat resources) × Rodeo resource multiplier)
```

Equipment percentages add across the party's equipped item stats before entering the fight-only reward transaction. Rodeo multipliers compose multiplicatively. Current Rodeos supply no `rollsPercent`, so the current Shootout roll bonus is `max(0, equipment lootItems)`. `lootItems` adds whole weighted rolls; it does **not** multiply resource quantities in current code. These modifiers apply only when a Shootout reward is generated; they do not grant Off-Trail money or rewards. Source: `Globals/ItemGeneration.gd:353–384,393–442`; `Shootout/Shootout.gd:695–718`; `Shootout/ShootoutRodeoManager.gd:395–399`.

## 5. Modifier sources, stacking, and lifetime

| Source | Stacking/replacement | Lifetime and owner | Important limitation |
|---|---|---|---|
| Actor base data | Establishes the actor's initial values | Authored actor definition | Raw data is not automatically a derived stat |
| Class data | Class Magazine, belt space, Moves, Jammed payload, and position immunity are consumed by their respective systems; Explosive base is added by the basic attack resolver | Class assignment/fight | **Class Sand is not projected; class Explosive is absent from the Journal effective value** |
| Equipment | Supported contributions aggregate in the Party calculator or dedicated consumers; duplicate affix keys add | While equipped; Party owns item instances | Unsupported affix keys are descriptive, not active |
| Journey injury | One persistent raw injury pool per member; converted with `injuryRate` to MxHP loss | Party; explicit recovery/Town reset | Raw injury damage is not the same unit as lost MxHP |
| Party journey modifiers | Independent instances sum matching paths; `replaces` removes only the named definition with matching scope/member | Party; authored number of completed Shootouts | Applied at fight setup through `M`; absent from Journal effective values |
| Always/conditional Rodeo stats | Matching flat amounts add; conditions re-evaluate on query | Fight/Rodeo condition | Read before journey and ordinary effects |
| Triggered Rodeo stats | Matching flat amounts add; direct `maxHp` uses explicit reversal | Authored Turns or rest of fight; fight-end cleanup | `maxHp` is a special direct path, not generic `mxHp` |
| Ordinary `stat_modifier` | Independent instances add matching supported flat integer paths | Authored Turns, ticked at target Turn end; source death removes them | Accepted `mxHp` currently has no consumer; percent paths are rejected |
| Cylinder modifier | Replaces previous ordinary modifier; re-derives from Magazines | Until replaced or fight ends | Does not change special Chambers |
| Equipment `cylinderIncrease` | Projected as a Cylinder pattern in `stats.cylinderPatterns`; adds to overlapping base Chambers without changing length | Current fight/equipment projection (`CharacterStatCalculator`); patterns copied into actor stats | Pattern values are ints −3..3, length 2–6; multiple sources sum then clamp 0–3; legacy scalar items stay inactive (D-01) |
| Bleed/Poison/marks/control effects | Per-effect rules in §6 | Fight-scoped Turn/Round lifecycle | Not all are stat modifiers; healing/cleanse rules differ |
| Loot modifiers | Rodeo flats add; multipliers multiply; equipment percentages add before composition | Fight reward transaction, consumed once | No Off-Trail reward application |
| Future Supply modifiers | Must be an explicit new Party-owned source; no implementation yet | Defined by Supply Feature | Must not use transient Turn effects for Trail/Shootout-count buffs or redefine core-stat formulas |

### 5.1 Persistent stat data and active fight data

- `CharacterStatCalculator.projectCharacter()` produces Journal base/effective values and persistent contribution provenance.
- `Party.getFightData()` projects effective HP, equipment, injury, resolved Moves, belt data, and Party journey `eventStatModifiers`; persistent knockout/downed modifiers are not projected or applied.
- `Shootout.getModifiedStat()` then applies fight-scoped and Event-journey modifiers to a supplied base path.
- `actor.stats` in a Shootout is the projected fight-start payload, not the Party's mutable equipment dictionary.
- Journal projection is read-only; it does not consume RNG, apply Event modifiers, or synthesize a future Supply buff.

Sources: `Globals/CharacterStatCalculator.gd:141–186`; `Globals/Party.gd:1590–1604`; `Globals/CombatLoadoutProjector.gd:1–71`.

## 6. Fight-effect catalog: design versus runtime

| Effect | Existing design rule | Current stacking/calculation | Actual lifetime/removal |
|---|---|---|---|
| **Bleed** | Newer design: combined stacks; every two total stacks deal one pre-resistance damage at the target's Turn start; EffectManager healing removes stacks ([Effects](Effects.md) lines 9–24,150–155) | All applications add stacks. `floor(total / 2)` damage, then Bleed resistance. `ShootoutEffectManager.healActor()` and explicit cleanse remove the authored amount, largest stored entry first. Direct Rodeo `heal` operations restore HP without this Bleed cleanse | Persists until cleansed/healed through the EffectManager or fight/actor cleanup. Older `Combat.md` prose about highest-affliction replacement is stale |
| **Poison** | Stack amount and duration; tick at Round start; wears off about 35% per Round | Each stack ticks independently after resistance; Round-end amount becomes `floor(amount × 0.65)` | Stack removed when amount < 1 or authored `roundsLeft` reaches 0; cleanse can remove it. Resistance changes only the Round-start tick; wear-off independently floors the stored, unresisted integer amount |
| **Cylinder** | Increase/decrease selected/all Chambers; replaces previous modifier | Rebuilds from source Magazines; numeric results clamp 0–3 | Until replaced/cleared or fight end |
| **Mark** | Prime for one Round, then next damage triggers bonus damage/effects; does not stack | New mark replaces old. In the basic-attack incoming hook, an active mark adds bonus damage/effects and consumes itself; `damageVsMarked` may add damage. Attack abilities do not read or consume it | Authored/default expiry currently 2 Round-end ticks including the priming transition; trigger, cleanse, expiry, source death, or fight end |
| **Damage-type mark** | Matching damage type gains bonus damage for one Round; does not stack | New mark replaces old; the basic-attack incoming hook adds flat damage for a matching type and marks the target for the affix check. Attack abilities do not supply a damage type to this hook | Removed at Round end, cleanse, source death, or fight end |
| **Damage piercing** | Stack to a limit; only reclaim blocked defense | Instances add with equipment into one pool, capped by actual blocked damage | Target Turn-end countdown; explicit/random-affliction cleanse; up to four stored instances |
| **Damage decrease** | Stack to a limit; reduce outgoing damage | Flat subtraction after piercing | Target Turn-end countdown; explicit/random-affliction cleanse; up to four stored instances |
| **Taunt** | Redirect attacks against protected positions; defensive payload shares Taunt lifetime | One current Taunt per caster; per-position redirect can produce multiple hits. Damage reduction and Turn-start healing are read from the active payload | Authored Rounds; Round-end countdown; explicit/random-affliction cleanse; caster death/fight cleanup. It is not broken by being hit |
| **Silence** | Blocks Abilities, not attacks, Items, or Ducks | New Silence replaces old; usability blocks every Move category except `duck`, so Ducks remain available and belt Items are not filtered | Target Turn-end countdown; explicit/random-affliction cleanse; immunity refuses application. There is no basic Attack action in the ordinary action panel |
| **Instant heal** | Restore HP; beneficial, not randomly cleansed | Adds current HP up to current max and removes the same amount of Bleed stacks | Immediate |
| **Heal over time** | Restore HP at target Turn start | Independent instances heal and decrement | Authored Turns; beneficial; not picked by random cleanse |
| **Flat stat modifier** | Data-driven positive/negative combat stat changes | Matching path amounts add through `M` | Target Turn-end countdown or unlimited for the fight; source death cleanup. Consumer support varies by path |
| **Position disruption** | Force a target along the row, clamped to positions 1–4 | Immediate occupancy-aware squeeze; class `positionImmune` rejects it | Immediate, not a timed effect |
| **Hit-quality floor** | Reserved Rodeo operation such as Natural Gunslinger | `max(numeric Chamber, highest applicable floor)` | While the always-on Rodeo condition holds; no persistent Cylinder rewrite |
| **Jammed payload** | Special Chamber produces a class-authored effect instead of an attack | Applies the class `jammed` effects to self/selected target and advances | Depends on the payload; not a standalone timed stat |

Runtime source: `Shootout/ShootoutEffectManager.gd:137–218,231–400,403–506,509–607`; `Shootout/ShootoutCylinderManager.gd:113–218`; `Shootout/ShootoutRodeoManager.gd:119–133`; `Shootout/ShootoutTargetingManager.gd:153–174`.

## 7. Equipment affixes and other stat-like item data

### 7.1 Current affix support

All equipment effects below normally last while the item is equipped. “Basic attacks only” means the effect is not reached by the ordinary attack-ability formula in §4.4.

| Affix/item field | Item unit | Actual combat/stat consumer | Scope and limits |
|---|---|---|---|
| `revolverDamage` | Flat | Added to `weapon.baseDamage` when the equipped weapon's family is `revolver` | Basic attacks only; does not add to `damage.lead.revolver` |
| `rifleDamage` | Flat | Added to `weapon.baseDamage` when the equipped weapon's family is `rifle` | Basic attacks only; does not add to `damage.lead.rifle` |
| `shotgunDamage` | Flat | Added to `weapon.baseDamage` when the equipped weapon's family is `shotgun` | Basic attacks only; does not add to `damage.lead.shotgun` |
| `gunpowderDamage` | Flat | Sentinel-aware contribution to `stats.damage.explosive.gunpowder`: replaces a negative current value, otherwise adds | Basic attacks only |
| `liquidSkullDamage` | Flat | Sentinel-aware contribution to `stats.damage.explosive.liquid`: replaces a negative current value, otherwise adds | Basic attacks only |
| `shrapnelDamage` | Flat | Sentinel-aware contribution to `stats.damage.explosive.shrapnel`: replaces a negative current value, otherwise adds | Basic attacks only |
| `sixShootin` | Flat | Projected core value; currently Draw/Sharp Shot scaling and display | Real Move consumer, missing Lead derivation |
| `highTailin` | Flat | Projected core value; per-Round initiative | Live |
| `taffyin` | Flat | Projected core value and generic modifier target | No authored combat consumer |
| `mxHp` | Flat | Equipment-only MxHP addition before journey injury | Live; generic modifier with the same name is a different unsupported path |
| `style` | Flat | Projected Style; basic weapon defense | Basic attacks only; Taffyin' absent |
| `sand` | Flat | Projected Sand; basic weapon defense | Basic attacks only; class Sand absent |
| `initiative` | Flat | Added to modified High Tailin' for turn order | Live, separate from High Tailin' |
| `damageVsMarked` | Flat | Extra damage against an active/matching mark | Basic attacks/incoming-damage hook only |
| `damagePiercing` | Flat | Adds to the actual-blocked piercing pool | Basic attacks/outgoing-damage hook only |
| `cylinderIncrease` | Cylinder pattern | Adds pattern values to existing Chamber positions within weapon-driven length; no append/length change | Implemented: ints −3..3, length 2–6, overlap-only; multiple sources sum and clamp 0–3; legacy scalar inactive |
| `negativeEffectPotencyReduction` | Whole percent | Adds to both Bleed and Poison resistance | `/100` conversion; final resistance clamp 0–1 |
| `damageTakenReduction` | Whole percent | General incoming-damage reduction | Adds with Taunt reduction; total lane capped at 90% |
| `damageTakenReductionTaunting` | Whole percent | Additional reduction while Taunting | Requires active Taunt; same 90% cap |
| `mxHpHealTauntingPerTurn` | Flat HP | Additional Turn-start healing while Taunting | Current HP capped at current MxHP |
| `silenceImmunity` | Flag | Refuses Silence before storage | Positive value means immune |
| `beltSpace` | Flat slots; base Belt field | Belt base plus class belt space | Only the equipped Belt item's field is projected; not a rolled `AffixData` key |
| `lootGold` | Whole percent | Fight money multiplier after Rodeo flat/multiplier composition | Party equipment percentages add; no Off-Trail reward |
| `lootItems` | Whole percent | Extra whole weighted item rolls | Party equipment percentages add; no resource-quantity multiplier |
| `grantedMoves` | Move ids; base item field | Resolves equipment-granted Moves into available/active loadouts | Four active Move cap and last-offensive-Move protection apply |

Sources: `Globals/CombatStatRegistry.gd:12–79`; `Globals/CharacterStatCalculator.gd:51–138,308–352,413–448`; `Globals/CombatLoadoutProjector.gd:20–71`; `Globals/ItemGeneration.gd:353–442`; `Shootout/ShootoutEffectManager.gd:421–506`; `Shootout/ShootoutCylinderManager.gd:68–83,164–180`.

### 7.2 Affix generation, eligibility, and descriptive values

- Every randomly generated item rolls a prefix and suffix regardless of rarity; numeric values use `Data/Items/AffixData.gd`, and flags roll as 1.
- `CombatStatRegistry.AFFIX_DECISIONS`, through `isGenerationEligible()`, filters new affix rolls in `ItemGeneration._rollAffix()`; rolled vendor stock uses the same generator. `AffixData.EXCLUDED_AFFIXES` is a separate exclusion record, not an additional production roll/stock filter.
- Equipment ownership validation sends a weapon to `weapon` and equipment to its authored armor slot. The current calculator then sums supported stats from every equipped item; **there is no separate per-affix slot whitelist**.
- Fixed legendary stats use the same projection paths as other equipment. Unsupported legacy keys remain descriptive because no calculator/combat consumer reads them.
- Raw item tooltips can show an affix that `compare()` does not expose as a fixed comparison row. “Present on item” and “active on character” are separate facts, but the distinction comes from actual projection support, not a hidden affix-slot rule.
- Affix ranges are balance data, not canonical formulas; this document intentionally does not duplicate every roll range.

Sources: `Globals/ItemGeneration.gd:256–301`; `Data/Items/AffixData.gd:203–234,236–301`; `Globals/CombatStatRegistry.gd:37–79`; `Globals/CharacterStatCalculator.gd:51–138,308–352,413–448`; `Globals/InventoryRules.gd:129–134`.

### 7.3 Reserved or legacy stats

| Key | Current reason/status |
|---|---|
| `turnOrder` | Duplicates the implemented `initiative` contract |
| `mxEn` | No energy system |
| `lassoDamage` | No supported Lasso-damage modifier system; Lasso offense is weapon-only by design |
| `lootGems` | No gem-loot modifier system |
| `liquidSkullDuration` | No decided duration mechanic |
| `poisonAffliction` / `bleedAffliction` | No decided equipment-affliction contract |
| `negativeEffectDurationReduction` | No decided duration-reduction mechanic |

These are excluded from new rolls and stock. Existing items remain importable/wearable/sellable with their text and pricing. No system should infer a new effect solely from these keys.

## 8. Authored modifier sources

### 8.1 Class contributions

| Class | Belt | Authored Sand | Explosive base | Other stat-like class behavior |
|---|---:|---:|---:|---|
| Gunslinger | 1 | 1 | 0 | Magazine, class Move grants, Jammed self-decrease |
| Bobtail Guard | 2 | 3 | 0 | Magazine, class Moves, Jammed self-decrease |
| Line Rider | 2 | 1 | 0 | Magazine, class Moves, Jammed self-decrease |
| Dust Whisperer | 5 | 0 | 3 | Magazine, utility/affliction Moves, Jammed self-decrease |
| Bottle Courage Bulldozer | 1 | 4 | 0 | Magazine, class Moves, `positionImmune`, Jammed self-decrease |

**Gaps:** authored Sand is not merged by the Party calculator or direct enemy setup. Class Explosive has a basic-attack consumer, but the Party calculator does not include it in effective Explosive; the Journal's separate class-modifier description can therefore promise a value missing from its own stat row. Magazine, belt space, Moves, Jammed, and position immunity have their respective consumers. Source: `Data/Shootout/Classes/*.gd`; `Globals/CharacterStatCalculator.gd:51–108,355–390`; `Actors/BaseActor.gd:16–28`; `Shootout/ShootoutActionResolver.gd:205–235`.

### 8.2 Current journey-modifier definitions

`Data/Events/ModifierData.gd` owns stat deltas and replacement metadata; Event outcomes own scope and duration. Independent instances add unless the explicit `replaces` rule applies.

| Definition id | Stat delta | Replacement | Current authored scope/Shootout duration |
|---|---|---|---|
| `steady_hands` | `damage.lead.revolver +1` | None | Member: 1 or 2 Shootouts depending on Event; party: 1 |
| `shaken` | `highTailin -2` | None | Member: 2; party: 2 |
| `shaken_less` | `highTailin -1` | Replaces `shaken` with matching scope/member | Party: 2 |
| `stung` | `sixShootin -3` | None | Member: 4 |
| `wounded` | `highTailin -2` | None | Member: 4 |
| `reinvigorated` | `highTailin +3` | None | Party: 4 |
| `drained` | `sixShootin -3` | None | Party: 4 |

Party scope projects onto each recruited member at fight setup. Member scope requires a current recruited member. `Party.consumeCompletedShootout()` decrements every active instance once per acknowledged completed Shootout, including departed/archived members; expired instances are removed. `shaken_less` fails with `modifier_not_active` when its replacement target is absent.

Sources: `Data/Events/ModifierData.gd:9–89`; `Data/Events/Overworld/GenericEvents.gd:334–361,377–449`; `Data/Events/Overworld/KipleyWildsEvents.gd:277–296`; `Data/Events/Locations/KipleyWildsLocationEvents.gd:113–120,172–197`; `Data/Events/Locations/GenericLocationEvents.gd:265–272`; `Globals/Party.gd:937–959,1020–1086`; `Shootout/EventModifierProjector.gd:8–24`.

### 8.3 Current Rodeos

| Rodeo | Current effect | Stacking/lifetime |
|---|---|---|
| Happy Shot | Self High Tailin' +2 in column 1; +1 per party level after level 1 | Always-on while the position condition holds; re-evaluated by `M` |
| Iron Nerve | At Turn end below 75% HP, self Sand +2 once per fight | Triggered modifier for the rest of the fight |
| Camaradería | At fight start, ally directly in front gains direct `maxHp +2`; +1 per party level after level 1 | Fight-long; explicit reversal at fight end; no automatic current-HP heal |
| Natural Gunslinger | Always-on hit-quality floor 2 | Numeric Chambers become at least Hit while applicable |
| Backpocket Check | On a player victory, fight money +10; +5 per party level after level 1 | Fight-end loot modifier, consumed by reward generation |
| Leaders Duck | Every second owner Turn end, move self one column backward | Immediate position change; row/squeeze rules apply |
| Camp Caretaker | At each Turn end, cleanse one random affliction from each adjacent ally | Immediate cleanse; only current affliction types are eligible |

Sources: `Data/Shootout/Rodeos/*.gd`; `Shootout/ShootoutRodeoManager.gd:50–100,119–202,269–404`.

### 8.4 Current Move/Item stat usage

| Content | Actual stat/modifier behavior |
|---|---|
| Draw | Attack ability: `5 + int(0.25 × modified sixShootin)` before quality |
| Sharp Shot | Same Six Shootin' scaling as Draw |
| Dead Eye | Targeted player-side actor: `damage.lead.revolver/rifle/shotgun +1` for 2 Turns; useful only to the basic-attack path under current formulas |
| Bottle Up | Targeted player-side actor: `sand +2` for 2 Turns; useful only to the basic-attack defense path |
| Keep Your Head | Duck: targeted player-side actor gains Taunt for 2 Rounds with 25% reduction in the incoming-damage hook and 1 HP at that actor's Turn start |
| Lasso Yank | Non-attack ability: fixed backward `disrupt_position` by 1 column; applies no `damage_type_mark` and does not read the unimplemented `lassoDamage` affix |
| Other authored Moves | Fixed `baseAmount`, fixed effect payloads, Cylinder changes, heals, cleanses, marks, Taunt, Silence, or position disruption; no additional `scalingStat` consumers |
| Current consumables | Paregoric, Laudanum, Doctor's Kit, Smelling Salts, and Nettle Pouch use fixed healing/effect payloads; no stat scaling |

Sources: `Data/Shootout/Moves/Draw.gd:4–11`; `Data/Shootout/Moves/SharpShot.gd:4–10`; `Data/Shootout/Moves/DeadEye.gd`; `Data/Shootout/Moves/BottleUp.gd`; `Data/Shootout/Moves/KeepYourHead.gd`; `Data/Shootout/Moves/LassoYank.gd`; `Shootout/ShootoutActionResolver.gd:74–140`.

### 8.5 Enemy AI projection parity

Enemy AI estimates Move scaling with raw `actingActor.stats[moveData.scalingStat]` and ignores Chamber quality, incoming marks, defense, and the shared `M` modifier order in that estimate. Runtime Move resolution uses modified scaling and quality. This is an AI scoring discrepancy, not a separate stat formula. Source: `Shootout/ShootoutEnemyAI.gd:244–268`; `Shootout/ShootoutActionResolver.gd:82–105`.

## 9. Presentation and projection parity

| Surface | Current values | Missing or different modifiers |
|---|---|---|
| Journal Character tab | 18 persistent rows: MxHP; three core; three Lead; three Explosive; Lasso; Style/Sand; two resistances; weapon family/base damage; belt space | No Rodeo, journey Event modifiers, fight effects, or future Supply effects yet. Class Explosive is absent from the effective stat value |
| Journal persistent modifiers | Journey injury, class contributions, and equipment in provider order | Not the full `M` fight value; the class Explosive description currently disagrees with the effective Explosive row |
| Shootout stat panel | Six Shootin', High Tailin', Taffyin', three Lead paths, Style, and Sand through `M` | Does not show all 18 rows or every modifier/affix |
| Item detail | Raw authored affixes and granted Moves | Can include descriptive legacy values that are not active |
| Inventory comparison | Domain-supported active contribution deltas only | Deliberately hides unsupported descriptive deltas |
| AI Move estimate | Raw authored scaling stat | Ignores `M`, quality, and downstream damage modifiers |
| Actual action resolver | Depends on action category as described in §4 | Basic attack, attack ability, non-attack ability, Duck, and Item are not interchangeable |

Source: `Docs/System Design/Journal/Character.md` lines 59–96; `Globals/CharacterStatCalculator.gd:141–186,308–390`; `Shootout/Shootout.gd:787–806`.

**Pre-Supply presentation requirement:** the same member, equipment, core modifiers, and action must produce explainable Journal and Shootout values. If a stat is derived from another stat, the source tooltip must expose that contribution rather than silently adding a second hidden bonus.

## 10. Required closure before Supplies

The code-level phases, test matrix, ownership map, and fillable design decisions live in [Stats and Modifiers Implementation Plan](../Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md). That iterative document is the execution source for this closure gate.

This section is the implementation gate requested for Supplies. It does not authorize changing existing mechanics without resolving the listed design choices.

### 10.1 Blocking design/implementation gaps

| Priority | Gap to close | Required decision or implementation outcome |
|---|---|---|
| **P0 — core offense** | Six Shootin' does not determine Lead as the original design states | Decide the exact Six Shootin' → Lead formula and which attack categories receive it. Preserve Draw/Sharp Shot intentionally or replace their scaling deliberately; avoid double-counting. Implement through one shared derivation used by real combat and presentation |
| **P0 — core defense** | Taffyin' does not determine Style; class Sand is not applied | Decide the exact Taffyin' → Style formula and class Sand merge. Implement both for Party and direct enemies without double-counting actor/equipment values |
| **P0 — combat reach** | Lead, Style, Sand, Explosive affixes, piercing/decrease, marked bonuses, and damage reduction primarily serve the basic-attack resolver, while ordinary combat uses Move categories | Decide which attack abilities are weapon attacks and which deliberately bypass weapon stats. Implement the chosen model for actual player and AI actions, or explicitly document and test the intentional split before Supply promises weapon/stat buffs |
| **P0 — MxHP** | Generic `mxHp` modifiers are accepted but have no consumer; direct Rodeo `maxHp` is a separate path | Define one MxHP modifier contract and apply it consistently to equipment, journey/fight modifiers, Rodeos, current HP, the 1-HP floor, and Journal provenance. Do not confuse `injuryDamage` with direct MxHP loss |
| **P1 — Party weapon types** | The Party calculator hardcodes `weapon.type = "lead"`; current rollable bases are Lead only | Before Party Explosive/Lasso weapons are enabled, project the correct weapon type and test its offense/defense path. Do not infer that current Explosive/Lasso affix support makes those weapons usable |
| **P1 — projection parity** | Journal excludes `M` and class Explosive from effective values while describing class Explosive as a modifier; Shootout shows only a subset; AI uses raw scaling | Define the intended base/effective/fight-value presentation, fix class-stat provenance parity, and make AI estimates use the same combat projection as resolution where feasible |
| **P1 — affix promises** | Registry status does not imply consumer support; several effects are basic-attack-only | Add content/validation and presentation distinctions for active, descriptive, reserved, and unsupported stats. No new Supply stat may ship without an actual consumer test |
| **P1 — documentation** | Several documents assert contradictory current behavior | Reconcile the documents listed in §11 after the formulas and action-category decisions are implemented |

### 10.2 Existing design questions that must not be silently resolved by code

- Exact coefficient and order for Six Shootin' contributing to Lead, including whether the existing independent `damage.lead.*` bases remain.
- Exact coefficient and order for Taffyin' contributing to Style, including equipment Style and any class contribution.
- Whether attack abilities should use weapon base damage/family defense, remain bespoke abilities, or explicitly declare per-Move participation in the shared weapon-stat pipeline.
- Whether `mxHp` is the sole generic modifier spelling and how direct `maxHp` Rodeo changes are represented afterward.
- Universal floors for negative core/offense/defense stats. Current code guarantees final damage ≥ 0 and effective MxHP ≥ 1, but not a universal nonnegative core-stat floor.
- Whether any current effect mismatch is intended: piercing/decrease ignore their `damageType`; mark expiry counts its priming Round; Poison wear-off floors the stored, unresisted amount independently of resistance; older `Combat.md` wording implies a basic-attack fallback under Silence even though ordinary actions expose Moves/Items rather than a basic Attack.
- Whether the older `Combat.md` damage-pipeline ordering should change to the implemented quality → defense → piercing/decrease → marks/reduction → round/floor order.

### 10.3 Acceptance gate for “stats are fully implemented”

Before Supply work starts, all of the following must be true for every stat that Supplies references:

1. A written formula identifies every source, coefficient, unit, clamp, and rounding step.
2. At least one real player-facing action consumes the stat, not merely a resolver unit test or UI read.
3. Basic attacks and every relevant Move category either share the intended formula or have an explicit tested exception.
4. Equipment, journey modifiers, Rodeos, ordinary effects, and derived contributions stack in a documented order without double-counting.
5. Journal base/effective values, Shootout values, AI estimates where applicable, and actual resolution agree or clearly label their different scope.
6. MxHP modifiers interact correctly with current HP, injury, healing, direct max-HP effects, and the minimum of 1.
7. Style/Sand class/equipment/core sources work for Party members and direct enemies.
8. Bleed/Poison contributions use normalized or percentage-point units consistently and have boundary tests at 0% and 100%.
9. Cylinder changes preserve special-Chamber rules, clamps, replacement semantics, and fight lifetime.
10. Every Supply-facing affix/stat path has positive, negative, stacked, expired, and save/Continue tests where its source requires persistence.
11. Content validation rejects unsupported stat promises rather than accepting inert paths as “fully supported.”
12. This document and the related design documents are updated in the same change as the implementation.

### 10.4 Not automatically required for Supplies

Reserved MxEN, gems, Liquid Skull duration, affliction affixes, negative-effect duration reduction, Lasso damage, and unrelated future systems do not need to be invented merely to close the Supply prerequisites. Supply content must avoid them until separately designed. Overworld wagon speed likewise needs a deliberate Supply/Kilter projection; it must not be inferred from High Tailin'.

## 11. Documentation reconciliation queue

| Current statement | Problem | Required treatment after closure |
|---|---|---|
| `Docs/Combat.md:21` previously said full definitions lived in a stats doc “TBD” | Resolved by the current link to this document | Keep Combat's high-level intended roles and maintain the link |
| `Damage and Stats.md:19–20` defines Six Shootin' → Lead and Taffyin' → Style, while lines 39 and 67 describe their absence | Mixed target and current state without one authoritative formula | Record the decided formula, implementation status, and any Move-category exceptions |
| `Inventory and Equipment.md:677` says almost every non-core affix and equipment Move grant has no effect | Stale: Explosive, initiative, Cylinder, resistance, damage, healing, loot, and grants have consumers | Replace with the support table in §7 and explicit remaining gaps |
| `Inventory and Equipment.md:708` again says equipment-granted Moves need implementation | Stale | Point to `CombatLoadoutProjector` and current grant tests |
| `Content and Balance Catalog.md:34` lists only `second_wind` and `marked_trail` as supported journey modifiers | Stale and names definitions not present in current `ModifierData` | Replace with the seven definitions in §8.2 or link to their canonical data |
| `Rodeos.md:21–22` says most Rodeos are not implemented | Stale for the current seven authored Rodeos | Link to §8.3 and describe any genuinely missing future operations separately |
| `Rewards.md:23–25` says equipment loot affixes are not merged | Stale | Link to §4.8 and `ItemGeneration` composition tests |
| `Moves Items and Ducks.md:95,118` says attacks, Items, and Ducks remain available under Silence | Ducks and Items do remain available; ordinary actions expose no basic Attack | Preserve the working Duck/Item behavior and reconcile the basic-attack wording/action taxonomy |
| `Combat.md:135–139` says only the highest Bleed applies and stored Bleeds replace one another | Conflicts with the newer combined-stack Bleed rule | Keep the newer `Effects.md` combined-stack rule |
| `Turns and Initiative.md:27–29,95` calls effect initiative modifiers pending | Stale for flat effect modifiers and equipment initiative | Mark implemented; retain only balance/open design questions |
| `Cylinders.md:18–28` calls Cylinder UI display pending | Stale if referring to the current Shootout UI | Verify presentation separately; do not confuse UI status with stat mechanics |
| `Supply Feature.md` §7 summarizes Supply-facing stat integration | It is subordinate to this document's core-stat formulas and closure gate | Keep the current cross-links; update Supply-facing rows alongside stat implementation rather than duplicating a second formula contract |

## 12. Implementation ownership index

These are the code sources to update and test when closing this document's gaps. They are not additional owners of the design.

| Concern | Primary current code |
|---|---|
| Persistent Party stat projection and Journal provenance | `Globals/CharacterStatCalculator.gd` |
| Allowed modifier paths and affix generation eligibility | `Globals/CombatStatRegistry.gd` |
| Actor/fight-start data and direct enemies | `Actors/BaseActor.gd`; `Globals/Party.gd` |
| Shared fight-stat modifier order and Shootout display | `Shootout/Shootout.gd` |
| Basic attacks, Moves, Items, and weapon-family damage | `Shootout/ShootoutActionResolver.gd` |
| Initiative and Round/Turn lifecycle | `Shootout/ShootoutTurnManager.gd` |
| Cylinders, quality, special Chambers, and Cylinder modifiers | `Shootout/ShootoutCylinderManager.gd` |
| Status effects, resistance reads, damage hooks, healing, and Silence | `Shootout/ShootoutEffectManager.gd` |
| Rodeo conditions, stat changes, position changes, and loot modifiers | `Shootout/ShootoutRodeoManager.gd`; `Data/Shootout/Rodeos/` |
| Journey modifier projection and persistent countdown | `Shootout/EventModifierProjector.gd`; `Globals/Party.gd`; `Data/Events/ModifierData.gd` |
| Equipment affix generation and loot composition | `Globals/ItemGeneration.gd`; `Data/Items/AffixData.gd` |
| Class stats, Magazines, Moves, belts, Jammed, and immunity | `Data/Shootout/Classes/`; `Globals/CombatLoadoutProjector.gd` |
| Move scaling and effect payloads | `Data/Shootout/Moves/`; `Data/Shootout/Items/` |
| Player/AI action reachability and estimates | `Shootout/UI/ShootoutUI.gd`; `Shootout/ShootoutEnemyAI.gd` |
| Persistent character-sheet presentation | `UI/Journal/Tabs/CharacterTab.gd`; `Globals/Party.gd` |

When a formula or modifier lifetime changes, update this document, the affected specialized design document, and focused parity tests in the same change. Do not leave “current state” statements that describe an older implementation as if they were still factual.
