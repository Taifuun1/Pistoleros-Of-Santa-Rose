# Supply Feature

**Status: consolidated first-iteration design; not implemented.** This document combines the Supplies backlog and all resolved review answers. Statements about current code are integration references, not claims that Supplies already work.

Core-stat formulas, actual runtime status, and the prerequisite Supply implementation closure are governed by [Stats and Modifiers](System%20Design/Shootout/Stats%20and%20Modifiers.md) and its [implementation plan](System%20Design/Iterative/Stats%20and%20Modifiers%20Implementation%20Plan.md). Phases 0–6 are implemented and the full unfiltered suite passes 122/122; Supply implementation is unblocked. This document's §7 covers Supply integration rather than choosing alternative core-stat formulas.

The phased code-level implementation is in [Supply Feature Implementation Plan](System%20Design/Iterative/Supply%20Feature%20Implementation%20Plan.md).

This is the canonical Supplies design. The older Food/Drink/Sleep/Leisure attrition and character-recipe notes in [Pistoleros of Santa Rose](Pistoleros%20of%20Santa%20Rose.md) are idea material only. In particular, there is no Sleep supply and camping does not use character-owned recipes.

## 1. Purpose and gameplay loop

Supplies are shared-inventory items that support two overlapping activities:

- **Party attrition:** Prog, Fettle, and Kilter are derived totals of eligible carried items. On-Trail travel, first chunk discovery, and resolved Events can automatically consume those items.
- **Shootout preparation:** Drinks, Cigarettes, and Girlies can be activated from the Journal before combat to grant temporary buffs. Chuck can be cooked into party-wide meal buffs at camp. Tools repair wagon damage.

The intended loop is:

1. Buy supplies at a general store before Trail departure, subject to money and shared-inventory capacity.
2. Depart On Trail with any loadout, including no supplies; there is no mandatory purchase or minimum departure stock.
3. Spend supplies through automatic attrition, deliberate Shootout preparation, camping, and wagon repair.
4. Manage the consequences of low Prog, empty Fettle, and accumulated Kilter damage.
5. Return to Town. Keep unused supply items, recover journey injury, repair the Stagecoach, and clear supply-sourced buffs/debuffs.
6. Buy more supplies for the next Trail. Ordinary supply offers remain fixed; each store stocks two Camp items per Trail cycle.

Events may also grant supplies. Supplies are not healing consumables and are not used through a Shootout belt.

### 1.1 Existing contracts that remain authoritative

- `Locations` owns authoritative On/Off Trail state, Trail departure, and Town entry. Attrition and supply activation never infer Trail state from scene presence.
- `Party` owns carried item stacks, money, recruited members, equipment, journey injury, and persistent modifier state. The UI never mutates inventory arrays directly.
- The shared inventory counts occupied stacks. Supply items receive no hidden capacity allowance.
- General stores use fixed offers. Purchases are atomic and all-or-nothing when money or capacity is insufficient.
- Supplies are **not** minigame resources. Trail Return must not convert Chuck, Leisure, Parts, Tools, or Camp items into money or remove them as zero-value resources.
- Supplies are not Bankable gear and are not Shootout belt consumables.
- Save/Continue, New Game, content validation, and SceneManager modal policies apply to the complete feature.

## 2. Supply ledgers and automatic consumption

### 2.1 Derived totals

Each HUD number is calculated from current Party inventory; it is not a second meter or wallet.

| HUD type | Eligible items | Calculation | Items excluded from the total |
|---|---|---|---|
| **Prog** | Auto-consumable Chuck/comestibles (Cheap or Medium) | Sum quantities of carried Cheap/Medium Chuck items | Expensive items and Camp do not contribute |
| **Fettle** | Auto-consumable Drinks, Cigarettes, Girlies (Cheap or Medium) | Sum quantities of carried Cheap/Medium Leisure items | Expensive items do not contribute |
| **Kilter** | Parts | Sum quantities of carried Parts | Tools repair damage but do not contribute |

Rules:

- One eligible item unit contributes **one point** to its derived total.
- Automatic consumption does not scale with recruited roster size or the four-member Shootout formation.
- **Automatic attrition only uses Cheap and Medium items.** Expensive items are activation-only: they are never eligible for automatic selection or consumption and do not contribute to Prog/Fettle HUD totals or zero-stock checks.
- Automatic consumption may cost multiple units for cheaper items. Cheap/Medium `Auto-use units` ranges are inclusive; each successful trigger rolls its required amount from the trigger-derived deterministic RNG.
- The cheapest eligible item is consumed first. There is no player reservation or protection against automatic use.
- Passive attrition never activates the consumed item's buff.
- Deliberate use, cooking, and automatic consumption all change the same inventory and therefore immediately change the derived totals.
- Reaching zero through deliberate use does not cause an immediate injury or wagon-damage penalty. Prog and Kilter penalties occur on the next successful automatic trigger. Empty Fettle imposes no chunk-entry restriction; it only means there are no auto-consumable or activatable Leisure items available.

### 2.2 Cheapest-first transaction

For one successful automatic trigger:

1. Read the trigger's supply track and each eligible Cheap/Medium item definition's authored automatic-use range. Expensive items are excluded.
2. Sort eligible auto-consumable definition ids by ascending canonical store `unitPrice`, then by `definitionId` as a deterministic tie-breaker.
3. Roll the required consumption amount within the selected item's inclusive `Auto-use units` range using trigger-derived deterministic RNG. Consume from the cheapest available item first across split stacks. If its available quantity is less than the rolled amount, consume all of it and continue to the next-cheapest item with that item's own rolled amount.
4. Commit all consumption through one Party transaction. Never consume a whole stack when only part of it is required.
5. Emit one inventory update and one supply-feedback presentation describing the actual consumed items.
6. If some eligible stock was consumed but the required amounts exceeded all remaining eligible stock, do **not** also apply the zero-stock penalty. That penalty belongs to the next successful trigger that starts with no auto-consumable eligible stock.

Expensive items never appear in the eligible pool even when they are the only carried items of that category; activating one is always a deliberate Journal action.

Store prices must have one canonical source. Automatic selection must not use a second price table that can disagree with the vendor.

### 2.3 Worked ledger example

The party carries:

- 3 Apples and 2 Bread: **Prog 5**.
- 4 Whiskey: **Fettle 4**.
- 2 Parts: **Kilter 2**.
- 1 Tool and 1 Camp: no addition to those totals.

A successful travel trigger spends the rolled automatic-use amounts from Cheap Apples before Cheap Bread when Apples are cheaper. A successful first-discovery chunk trigger may consume Cheap Whiskey. A successful resolved-Event trigger consumes Medium Parts. Expensive items—such as Apple Jack, Gin, Saloon Madam, or Camp—never enter automatic attrition and remain available for deliberate activation. Tools never prevent Kilter damage by being consumed as Parts; a Tool must be activated deliberately to repair one damage level.

For example, carrying 3 Apples, 2 Bread, and 4 Whiskey with one Expensive Gin shows Prog 5 and Fettle 4; the Gin is not part of the automatic Fettle pool.

## 3. Trigger and depletion contracts

### 3.1 Trigger matrix

The initial roll chance is **50% per eligible trigger**, with independent knobs for each supply track. Shootouts never trigger automatic supply consumption.

| Trigger | Supply | Cadence and eligibility | Exactly-once/failure behavior |
|---|---|---|---|
| Actual Overworld travel | Prog | One roll per **20 travelled Overworld tiles** | Only real On-Trail player movement counts. Teleports, scene restoration, combat return, and large repositioning jumps do not count. Paused/modal time and Off-Trail movement do not bank distance. |
| First discovery of a generated-Location chunk | Fettle | One roll on a newly discovered chunk; the initial entry chunk does not trigger a roll | Revisits, backtracking, ordinary chunk streaming, and Save/Continue do not produce another discovery trigger. Failed/cancelled crossings do not trigger. |
| Resolved Event window | Kilter | One roll when the Event is resolved and dismissed | One roll per Event window, not per choice, sequence child, or outcome. `none`, `text`, ordered sequences, `reward_abandoned`, and accepted `encounter_launched` resolutions count once. Capacity refusal, an unacknowledged result, a failed launch, and a still-pending session do not count. A direct chunk Shootout with no Event window does not count. |
| Completed Shootout | None | No automatic Prog/Fettle/Kilter consumption | Shootout completion only advances active supply-buff durations. Victory, defeat, flee, and Vamoose count as completed Shootouts; rejected launches and failed scene loads do not. |
| Manual camping/item activation | None by itself | Deliberate inventory transaction | Camping, cooking, Leisure activation, and Tool repair do not cause an additional automatic attrition roll. |

Overworld event cadence and Prog cadence are separate systems. Sharing actual-distance input is allowed; sharing a roll or resetting one system's progress because the other triggered is not.

Each trigger uses deterministic RNG appropriate to its source. A settled trigger id must be consumed at most once, and reloading a save must not reroll an already-resolved roll.

### 3.2 Depletion behavior

| Supply at zero | Behavior | Depletion type |
|---|---|---|
| **Prog** | On the next successful travel-consumption roll, every recruited member loses **2 effective MxHP** through the shared journey-injury model. Travel remains available and the penalty repeats on later successful empty-Prog rolls. | Soft, repeatable attrition |
| **Fettle** | No exploration gate, stat debuff, or other additional penalty. New and previously discovered chunks can be entered normally. Because no Leisure items are carried, none can be activated for Shootout buffs until more are acquired. Successful first-discovery rolls at zero consume nothing. | Lost preparation options |
| **Kilter** | On the next successful resolved-Event roll, the Stagecoach gains one damage level. Busted is the lowest state and remains Busted on later failures. Events remain available. | Escalating wagon condition |

Fettle never blocks chunk entry. Its zero-stock consequence is the absence of Leisure items to activate, not a hidden debuff or movement restriction.

### 3.3 Starvation and MxHP math

Meal MxHP is added before journey injury is applied. Current Party projection computes pre-injury MxHP from actor base plus equipment, subtracts the injury penalty, and stores that pre-injury base plus penalty for Shootout reconciliation:

```text
baseMxHp = max(1, actorBaseMxHp + equipmentMxHp)
effectiveMxHp = max(1, baseMxHp - floor(injuryDamage / injuryRate))
Shootout effectiveMxHp =
  max(1, baseFightMxHp + temporary mxHp modifiers - journeyInjuryPenalty)
```

`mxHp` is the canonical spelling for both persistent and temporary modifiers. Current stats also allow generic `mxHp` effects and journey modifiers through `getCombatStat("mxHp")`; these are reconciled after modifier commits and cleanses. Outside Shootouts, current HP equals effective MxHP.

The injury store is raw `injuryDamage`, divided by each member's `injuryRate`; it is not a direct MxHP-loss counter. Therefore an empty-Prog trigger must add **`2 × that member's injuryRate`** to each recruited member's `injuryDamage`, or use an equivalent canonical direct-MxHP-loss command. Calling `Party.applyInjury(2)` directly would only add two raw injury-damage points and would not remove two MxHP reliably.

Additional rules:

- Effective MxHP never falls below 1.
- All recruited members are affected, including a benched fifth member.
- Camping and cooking do not restore HP, injury, Prog, Fettle, Kilter, or wagon damage.
- Existing non-camp recovery sources can still reduce the shared injury pool.
- Town recovery resets journey injury using the existing Town-entry command, restoring members to their buffed base MxHP before Town clears supply buffs.

## 4. Deliberate item activation

### 4.1 Leisure activation

Drinks, Cigarettes, and Girlies are activated from the Journal Inventory **before** a Shootout:

- Activation is allowed only **On Trail and inside Locations**, including generated WFC Locations and quest Locations.
- Activation is not available on the Overworld, Off Trail, in Town, during a Shootout, or during a scene transition.
- These supplies are not assigned to belts, do not consume belt space, and do not cost a Move.
- The item is consumed when activation is confirmed, not when a later fight begins or ends.
- Activation does not require advance knowledge of a future encounter. A valid recruited member target always exists while the party is nonempty.
- Leisure buffs last for **one completed Shootout**. Victory, defeat, flee, and Vamoose all consume that duration. Rejected launches and failed loads do not.
- A Leisure buff activated for the next Shootout is active at fight setup and expires at that Shootout's completion.
- Trail end or Town entry clears any unconsumed Leisure buff.

Target scopes:

| Item group | Target |
|---|---|
| Drinks | One selected recruited member |
| Cigarettes | One selected recruited member |
| Girlies | Every recruited member |
| “Party” scope generally | The whole recruited roster, up to five members, not only the four-member Shootout formation |

A benched member retains their targeted supply modifier until its normal expiry, but its Shootout countdown still advances when a Shootout completes; being benched does not preserve it indefinitely.

### 4.2 Tool activation

- One Tool repairs exactly **one wagon-damage level**.
- Tools are activated from the Journal Inventory, not automatically consumed as Parts.
- Activation with an undamaged Stagecoach is disabled and consumes nothing.
- The activation is atomic: consume one Tool and remove one damage level together.
- Tools cannot raise Kilter's derived number and cannot repair above Undamaged.
- Tools activate in both the On-Trail Overworld and Locations (decided); all use is On Trail.

### 4.3 Inventory command feedback

Every Use action shows the actual target, effect, remaining duration, and consumption before confirmation. Disabled actions expose a readable reason, including Off Trail, wrong scene, no valid target, no wagon damage, invalid item, or a conflicting modifier under the stacking rules chosen in §7.

Opening, inspecting, changing targets, or cancelling an unconfirmed activation consumes nothing.

## 5. Camping and meals

### 5.1 Camp availability and commitment

- A **Camp** item allows one camping action.
- Camp has `stackLimit = 1`; each Camp occupies its own inventory stack.
- Each general store stocks **two Camps per Trail cycle**. This stock limit is the normal two-camp availability per Trail, not a second `campsUsed` counter.
- Each Camp item remains a one-use item. If future Events grant extra Camps, those items also allow one camp each; there is no independent hard-coded two-use state.
- Camping is allowed **On Trail in the Overworld and in Locations**, subject to normal modal/transition restrictions.
- Pressing the Camp button consumes one Camp immediately and opens the camping screen.
- The camping flow has no cancellation/refund path once Camp is pressed. The Cook confirmation then consumes the selected ingredients and grants the meal exactly once.
- Camping itself has no recovery or other standalone effect. Its purpose is cooking a meal.

### 5.2 Cooking

The cooking model is freeform ingredient summation, not character recipes:

- The player chooses any carried Chuck ingredients, including duplicates across available stacks.
- There is no minimum ingredient count, maximum ingredient count, recipe list, character ownership requirement, or invalid ingredient combination beyond inventory validity and per-stat caps.
- Each ingredient contributes its §8 stat amount to the meal total.
- A stat total is limited by that stat's cap for the current party level. The cap table and whether it applies per meal or to final effective stats are in §7.6.
- The meal targets **all recruited members**, including the benched fifth member.
- The meal does not heal current HP or reduce journey injury. MxHP changes follow §3.3.
- Cook commits the selected ingredient consumption and resulting buff atomically. Failure consumes neither the ingredients nor grants a partial buff.
- Cooking uses actual ingredient instances/stacks; it does not create a separate food ledger.

### 5.3 Meal duration

A meal has both duration counters and expires when **either** is exhausted:

- **100 actual travelled Overworld tiles**, measured from cooking; or
- **4 completed Shootouts**, counting victory, defeat, flee, and Vamoose.

Distance inside Locations does not reduce the Overworld-distance counter. Failed movement, teleports, and scene-return displacement do not count. Rejected/failed Shootout launches do not consume a Shootout. Trail end or Town entry clears the meal regardless of remaining duration.

- Camping is blocked while a previous meal is active; the player must wait for meal expiry or Town/Trail reset before camping again.

## 6. Kilter damage and repair

### 6.1 Damage states

Kilter damage is an integer level from 0 through 3. There are no additional points or thresholds between levels. A successful consumption roll at zero Parts adds exactly one level, clamped at Busted. Direct Stagecoach-damage Events are **not** a separate first-iteration mechanic.

| Level | State | Base-stat modifier | Overworld speed modifier | Style / Sand modifier |
|---:|---|---:|---:|---:|
| 0 | Undamaged | 0 | 0% | 0 |
| 1 | Road-worn | -2 | -5% | -3 |
| 2 | Rattling | -4 | -15% | -6 |
| 3 | Busted | -6 | -25% | -9 |

These are total modifiers for the current level, not cumulative values added again for each level.

- Kilter’s “all base stats” scope is resolved in §7.7; included MxHP is applied before journey injury.
- Multiple Overworld-speed percentage modifiers are **added together**, then applied once to base speed. Effective speed floors at **85% of base speed** (the minimum permitted Kilter/wagon speed outcome).
- Kilter never grants a positive buff.
- Parts prevent future damage only by paying successful automatic Kilter triggers. They do not repair existing levels.
- One Tool removes one level. Thus Road-worn → Undamaged, Rattling → Road-worn, and Busted → Rattling.
- Returning to Town automatically repairs the Stagecoach to Undamaged.

### 6.2 Speed integration

The current Overworld wagon uses a base movement speed of 350 and has no general speed-modifier pipeline. Kilter therefore requires one authoritative effective-speed projection rather than direct writes from UI or individual Events, clamped to the 85% floor.

High Tailin' affects Shootout initiative, not wagon speed. Chuck does not add any Overworld-speed contribution in this iteration (§7.8).

## 7. Modifier and stat reference

`Stats and Modifiers` Phases 1–6 are implemented. Stats are read through canonical derived queries; no basic Attack action remains.

| Stat/path | Unit and current source | Current combat consumer | Supply relevance/caveat |
|---|---|---|---|
| `baseFightMxHp`, `journeyInjuryPenalty`, `mxHp` | `baseFightMxHp` = actor base + equipment; `mxHp` reconciled from base + temporary `mxHp` modifiers − journey-injury penalty, minimum 1 | Fight-start/current maximum HP; outside Shootouts current HP equals effective MxHP. Modifier commits/expiry reconcile max/current HP | Meal MxHP joins generic `mxHp` modifiers before journey injury. No `maxHp` stat exists |
| `stats.sixShootin` | Integer; actor/equipment + modifiers, minimum 1 | Feeds Lead: `floor(modified Six Shootin' / 2)`. No direct Move scaling | Bread/Peach feed this core stat |
| `stats.highTailin` | Integer; actor/equipment + modifiers, minimum 1 | Re-rolled each Round with equipment/initiative + random 0–4 for turn order | Cabbage/SPAM and Kilter initiative effect |
| `stats.taffyin` | Integer; actor/equipment + modifiers, minimum 1 | Feeds Style: `actor Base Style + floor(modified Taffyin' / 2)` | Beans/Tomato feed this core stat |
| `stats.damage.lead.revolver` | Derived from Six Shootin', never actor-authored; direct Lead modifiers add on top, minimum 0 | Added to Revolver weapon base in every attack-ability weapon attack | Curvy Cowgirl maps here |
| `stats.damage.lead.rifle` | Same derivation | Added to Rifle weapon base | Bare Ankle maps here |
| `stats.damage.lead.shotgun` | Same derivation | Added to Shotgun weapon base | Rough Rider maps here |
| `stats.damage.explosive.gunpowder` | Actor/equipment value + class `explosiveBase` + modifiers, minimum 0 | Added to Gunpowder explosive base damage/items | Candidate for Saloon Madam if included |
| `stats.damage.explosive.liquid` | Same model | Liquid Skull explosive item/effect context | Candidate for Saloon Madam |
| `stats.damage.explosive.shrapnel` | Same model | Shrapnel explosive item/effect context | Candidate for Saloon Madam |
| `stats.damage.lasso` | Displayed/defaulted, not a character-stat offense path | Lasso attacks use weapon base damage only and ignore Style/Sand | A Saloon Madam Lasso bonus requires a new decided mechanic |
| `stats.defense.style` | `actor Base Style + floor(modified Taffyin' / 2)` + direct modifiers; may be negative | Revolvers/Explosives subtract max(Style, Sand); Rifles add Style and subtract Sand; Shotguns add Sand and subtract Style | Cider/Gin/Sarsaparilla/Salt and Kilter target this value |
| `stats.defense.sand` | Actor Base Sand + class Sand + direct modifiers; may be negative | Same family rules as Style | Apple Jack/Sarsaparilla/Whiskey/Barley and Kilter target this value |
| `stats.resistances.bleed` | Normalized 0.0–1.0; equipment whole percent is divided by 100; combat clamps at tick | Reduces Bleed tick potency | Carrot contributes +10 percentage points (+0.10 normalized) |
| `stats.resistances.poison` | Normalized 0.0–1.0; same conversion/clamp | Reduces pooled Poison tick potency with round-up | Corn's +10% becomes +0.10 |
| `weapon.baseDamage` | Authored rolled base + matching weapon-family affix | Starting weapon base before derived offense and quality | Weapon families project their own type (Lead families or Lasso) |
| `beltSpace` | Class base plus equipped Belt field | Caps belt entries | Supply items do not use belts |
| `Cylinder` / Chambers | Equipped weapon Magazine determines final Cylinder length (2–6); character/class Magazines add within that length; numeric values clamp 0–3; special Chambers retain priority | Miss/Graze/Hit/Critical multipliers 0/50/100/150%; `cylinderIncrease` contributes a Cylinder pattern via `stats.cylinderPatterns` to matching positions without changing length | Implemented; Cigarettes still need special-Chamber/replacement decisions in §7.9. Legacy scalar `cylinderIncrease` item values stay inactive/descriptive (D-01) |

All current `attack_ability` Moves use the equipped-weapon pipeline. `previewMoveDamage`/`calculateMoveDamage` order is:

```text
weapon.baseDamage + derived offensive stat
→ Chamber quality multiplier
→ family defense (Revolver/Rifle/Shotgun; Explosive subtracts max(Style, Sand); Lasso ignores)
→ Move damageScaling (all current attack Moves use 1.0 placeholder)
→ blocked/outgoing piercing and damage decrease (typed effects match attack type; untyped apply all)
→ incoming mark bonuses, damageVsMarked, damage-taken reduction
→ floor at 0
```

There is no basic Attack action. Draw/Sharp Shot no longer add an independent Six Shootin' multiplier; they use the weapon pipeline. Read-only previews do not advance Cylinders or consume marks; real attacks commit marks after damage. Lasso uses weapon base damage only, while Explosive items use their own item base + Explosive bonus and no Cylinder quality. See [Stats and Modifiers](System%20Design/Shootout/Stats%20and%20Modifiers.md) for complete formulas.

### 7.2 Other current equipment affixes and derived modifiers

These are real equipment projection lanes, but not all are valid for ordinary journey/effect `stat_modifier` content.

| Affix/stat | Unit | Current behavior |
|---|---|---|
| `initiative` | Flat integer | Separate authored initiative contribution in turn-order creation; distinct from High Tailin'. |
| `damageVsMarked` | Flat integer | Incoming-damage bonus whenever the target has any primed, active, or damage-type mark. |
| `damagePiercing` | Flat integer | Untyped: reclaims blocked damage up to the amount actually blocked for every attack type; typed timed effects only match their damage type. |
| `cylinderIncrease` | Cylinder pattern | Adds its pattern values to matching Chamber positions inside the weapon-defined Cylinder length; never appends or lengthens. Implemented via `CharacterStatCalculator` → `stats.cylinderPatterns` → `ShootoutCylinderManager`; legacy scalar values are inactive (D-01). |
| `damageTakenReduction` | Whole percent | Incoming-damage reduction, clamped by the damage-effect pipeline. |
| `damageTakenReductionTaunting` | Whole percent | Incoming-damage reduction while taunting. |
| `mxHpHealTauntingPerTurn` | Flat integer | Turn-start healing while taunting. |
| `silenceImmunity` | Boolean flag | Prevents Silence application when positive. |
| `negativeEffectPotencyReduction` | Whole percent | Adds the same percentage-point resistance to both Bleed and Poison; equipment 25 becomes normalized 0.25. |
| `lootGold` | Whole percent | Fight-only money-loot multiplier; never an Off-Trail reward. |
| `lootItems` | Whole percent | Fight-only item-roll bonus; never an Off-Trail reward. |

The following legacy affixes are currently excluded from generation and have no supported supply effect without a new mechanic:

| Excluded key | Current reason |
|---|---|
| `turnOrder` | No distinct contract versus `initiative`. |
| `mxEn` | No energy system; display-only where present. |
| `lassoDamage` | No supported Lasso-damage modifier system. |
| `lootGems` | No gem-loot modifier system. |
| `liquidSkullDuration` | No documented duration rule. |
| `poisonAffliction` / `bleedAffliction` | No documented equipment-affliction contract. |
| `negativeEffectDurationReduction` | No documented duration-reduction rule. |

Supply items do not need to expose any of these additional affixes in the first iteration except where §8 explicitly says so.

### 7.3 Current modifier sources, stacking, and lifetimes

| Source/effect | Current stacking/read rule | Current lifetime |
|---|---|---|
| Actor/class/weapon base data | Establishes source values; class supplies Sand, Explosive base, Magazine, belt space, and traits; actor Lead is never authored | Authored definition |
| Equipment | Supported core/defense/weapon/other affixes aggregate in `CharacterStatCalculator`; unsupported affixes stay descriptive/inactive | While equipped |
| Core derivations | Lead derives from modified Six Shootin'; Style derives from Base Style + modified Taffyin'; minimums: core 1, Lead/Explosive 0, Style/Sand may be negative | Every canonical read |
| Journey injury | Raw injury converts through `injuryRate`; applied after MxHP modifiers in the shared formula | On Trail; Town entry resets |
| Rodeos | Read through canonical `Shootout.getCombatStat()` after fight-start/triggered modifiers; conditional Rodeos re-evaluate by query | Fight/Rodeo-specific trigger or condition |
| Party journey modifiers | Persisted in Party, sum matching flat paths, projected before ordinary fight effects | Authored completed-Shootout countdown |
| Ordinary `stat_modifier` effects | Add matching flat paths; `mxHp` changes trigger effective-MxHP/current-HP reconciliation; dead source/cleanse/expiry removes and reconciles | Authored Turns or fight end |
| Cylinder modifier | Re-derives from source Magazines and replaces the previous ordinary modifier | Until replaced or fight ends |
| Bleed | Combines stacks; every two stacks deal pre-resistance damage with round tick | Until healed/cleansed |
| Poison | One pooled stack; damage and finite duration add; Round-start `ceil(amount × (1−resistance))`; 35% wear-off and rounds countdown; cleanse removes half rounded up, minimum 1 | Until cleansed or rounds expire |
| Mark | Replaces; primes for one Round, then active bonus/follow-up consumed after real hit damage; read-only previews preserve it | Trigger, cleanse, or expiry |
| Damage-type mark | Replaces; matching attack type gains bonus damage | One Round/cleanse |
| Damage piercing/decrease | Typed effects match attack damage type; untyped apply all; additive lifetime with source | Authored Turns/cleanse |
| Taunt | Redirects attacks against protected positions with damage-reduction/heal payload | Authored Rounds; source death/cleanse cleanup |
| Silence | Blocks `ability` and `attack_ability` Moves; belt Items and Ducks remain available; no basic Attack exists | Authored Turns |
| Instant heal | Restores current HP up to MxHP and removes authored Bleed stacks | Instant |
| Heal over time | Beneficial instances heal at target Turn start | Authored Turns |
| Position disruption | Occupancy-aware movement clamped to columns 1–4; `positionImmune` rejects it | Immediate |

Current canonical stat-read order is:

```text
fight-start actor/equipment/class source values
→ modified source core (Rodeo → Party journey modifiers → ordinary fight effects)
→ derive Lead/Style (or add class Sand/Explosive)
→ target-path Rodeo → journey → ordinary-effect modifiers
→ consumer floors/clamps; damage floors at 0; MxHP reconciles separately
```

`Shootout.getCombatStat()` is the single combat read used by Moves, AI previews, and Shootout display. `mxHp` is special: `getEffectiveMxHp()` sums temporary `mxHp` deltas from an immutable fight-start base plus journey-injury penalty, and modifier commit signals call `reconcileAllMxHp()`. Supplies should use persistent Party-owned projections and the same canonical paths, not direct actor writes.

Current journey-modifier definitions, Event-authored scopes/durations, replacement rules, and persistence are indexed in [Stats and Modifiers](System%20Design/Shootout/Stats%20and%20Modifiers.md) §8.2. Those definitions demonstrate the existing persistent modifier boundary that Supply buffs should follow; they do not define Supply stacking. Supply recast/replacement choices remain separate in §7.5.

### 7.4 Resistance units and clamps

Current combat stores resistance as a normalized fraction and clamps at tick time. Equipment authors whole percentage points and converts them by `/100`.

Resolved Supply resistance values:

| Source | Authored text | Normalized result | Decision |
|---|---|---:|---|
| Carrot | `1 Bleed resistance` (legacy wording) | +0.10 | **+10 percentage points Bleed resistance** |
| Corn | `10% Poison resistance` | +0.10 | +10 percentage points Poison resistance |
| Multiple sources | Add percentage-point contributions before conversion | `clamp(total, 0.0, 1.0)` at the combat resistance read | Leave clamping to the final combat tick read |

Convert whole percentage-point Supply bonuses with `/100` before combining with normalized actor/equipment values. Do not author whole percentage-point values directly into normalized resistance. Kilter’s -3/-6/-9 are flat Style/Sand penalties, not Bleed/Poison resistance penalties.

### 7.5 Supply stacking and recast decisions

The following policy table is intentionally explicit so the remaining choices can be filled without searching other documents.

| Interaction | Current/default behavior where one exists | Resolved policy |
|---|---|---|
| Equipment + Supply flat stats | Equipment already aggregates before combat | Add supply contributions to the projected stat; no replacement by default |
| Event journey modifier + Supply flat stat | Event instances sum | Add rather than replace; supply has its own duration/source identity |
| Rodeo + Supply flat stat | Rodeo is the first combat read modifier | Add after/alongside journey modifiers unless a specific Rodeo changes the final value |
| Meal + meal | No current Supply rule | Can't camp when a previous meal is active |
| Same Leisure item recast on same member | No current Supply rule | Replace |
| Different Leisure items on same member | No current Supply rule | Independent stacking |
| Party-scope Girlie + member-scope Drink/Cigarette | Different effect families | May coexist; each retains its own source/target/duration |
| Kilter damage + Kilter damage | One exclusive current level | Never add duplicate copies of the current tier; only replace the level |
| Kilter + other speed modifiers | Additive percentages decided | Sum percentage-point modifiers, then apply once to base speed; final floor is 85% of base speed, which is the minimum from kilter debuffs |
| Cigarette + ordinary in-fight Cylinder modifier | Ordinary Cylinder modifiers replace one another | Separate Supply layer |
| Church Goers + Natural Gunslinger/other quality floors | Natural Gunslinger currently floors at Hit (2) | Use the maximum floor |
| Recruited/benched member duration | Existing journey modifiers count down even while departed/archived | Supply Shootout durations also count down for benched members; departed-member behavior follows the same policy |

Stats Phases 1–6 implemented these universal rules: Six Shootin', High Tailin', Taffyin' minimum 1; Lead and Explosive minimum 0; Style and Sand may remain negative; final attack damage floors at 0; effective MxHP floors at 1; resistance clamps to 0–100% at the tick read. The resolved Supply speed floor is 85% of base speed; no other Supply-specific negative-stat floor is added.

### 7.6 Meal cap table

Current party level comes from main-quest progression: level 1 at a New Game, level 2 after Pistoleros Regroup, and level 3 after Bank Robbery.

Meal caps are filled below. Caps apply to **each meal’s ingredient total** (not the final effective stat after equipment/events), and the party level captured is **the level when cooked**; leveling afterward does not recalculate an active meal.

| Party level | MxHP cap | Six Shootin' cap | High Tailin' cap | Taffyin' cap | Style cap | Sand cap | Bleed resistance cap (%) | Poison resistance cap (%) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 4 | 2 | 2 | 2 | 3 | 3 | 10 | 10 |
| 2 | 8 | 4 | 4 | 4 | 6 | 6 | 22 | 22 |
| 3 | 12 | 6 | 6 | 6 | 9 | 9 | 34 | 34 |
| Each later level | +4 | +2 | +2 | +2 | +3 | +3 | +12 | +12 |

Cap scope: **per meal**.

Level capture: **level when cooked**.

### 7.7 Kilter “all base stats” scope

Kilter’s “all base stats” scope is resolved below. MxHP contributes before journey injury, matching the meal formula; core stats Six Shootin’, High Tailin’, and Taffyin’ contribute directly, while derived Lead/Style, Explosive, Lasso, and initiative affix are not modified separately to avoid double-counting.

| Stat group | Include in Kilter's -2/-4/-6 modifier? | Notes |
|---|---|---|
| MxHP | yes | Added before journey injury like meal MxHP |
| Six Shootin' | yes | Core derivation is implemented; derived Lead is not modified separately |
| High Tailin' | yes | Direct initiative consequence |
| Taffyin' | yes | Core derivation is implemented; derived Style is not modified separately |
| Revolver/Rifle/Shotgun Lead | no | Derived offense stat |
| Gunpowder/Liquid/Shrapnel Explosive | no | Excluded |
| Lasso | no | Currently has no supported character-stat damage modifier |
| Initiative affix | no | Separate from High Tailin' |

### 7.8 Girlie and Chuck effect-scope decisions

Saloon Madam’s +4 applies only to the three equipped Lead weapon families below. It does not affect Explosive belt Items, Lasso, or Melee.

| Weapon family/type | Included? | Target path |
|---|---|---|
| Revolver | yes | `damage.lead.revolver` |
| Rifle | yes | `damage.lead.rifle` |
| Shotgun | yes | `damage.lead.shotgun` |
| Gunpowder Stick | no | `damage.explosive.gunpowder` |
| Liquid Skull Bottle | no | `damage.explosive.liquid` |
| Shrapnel Kaboom | no | `damage.explosive.shrapnel` |
| Lasso | no | No supported character-stat modifier |
| Melee | no | No character-stat offense contribution |

D-08 makes Gunpowder Stick, Liquid Skull Bottle, and Shrapnel Kaboom belt explosive Items; Saloon Madam does not affect them.

Chuck does **not** add any Overworld-speed contribution in this iteration. High Tailin' affects Shootout initiative only; wagon speed comes from Kilter and other non-Chuck systems.

### 7.9 Cigarette rules

Resolved Cigarette rules:

- Chamber positions are **1-based**: even means Chambers 2, 4, 6 and uneven/odd means 1, 3, 5.
- Numeric Chamber results clamp to 0–3 after modifications; they do not wrap.
- Weapon Magazine length (2–6) is the final Cylinder length; Virginio therefore always has a second Chamber. Equipment `cylinderIncrease` adds a Cylinder pattern only to overlapping positions and does not append/extend length; character/class entries beyond the weapon length are silently truncated (D-03).
- Church Goers and any other quality floors use the **highest applicable floor**; floors do not stack additively and do not alter stored Chambers.
- Cigarettes use a **separate Supply Cylinder layer**; ordinary in-fight Cylinder modifiers replace only their own layer and do not erase the Cigarette modifier.
- Cigarettes modify **numeric Chambers only**. Reload and Jammed are special Chambers, are not regular numeric Chambers, and never interact with Cigarette modifiers.
- Random Cylinder results are rolled once at activation, stored with the buff, and restored exactly on Save/Continue. They are not rerolled per attack, per Round, at fight setup, or on reload.

| Cigarette | Resolved base effect | Special/numeric behavior |
|---|---|---|
| Church Goers | Every numeric Chamber has minimum Graze (1); combined with higher floors via maximum | Reload/Jammed unaffected |
| Gold Rush | +2 to every even numeric Chamber (2, 4, 6) | Reload/Jammed unaffected |
| Good Samaritan | +2 to every odd/uneven numeric Chamber (1, 3, 5) | Reload/Jammed unaffected |
| Virginio | First numeric Chamber +3, second numeric Chamber -3 | Reload/Jammed unaffected |
| Wild West | Each numeric Chamber independently rolls to any numeric result 0–3 (Miss through Critical), including zero | Reload/Jammed unaffected; one activation-time roll per Chamber saved with the buff |

Wild West per-Chamber roll: **0–3 inclusive, independent, zero allowed**.

## 8. Supply data tables

These are the first-iteration authoring tables. Definition ids are stable snake_case ids; display names remain presentation, not lookup keys. Production item sprites use existing files under `Assets/`; `WagonParts.png` is the shared fallback for Tools until a unique tool sprite exists.

Common rules:

- `Price tier` is Cheap, Medium, or Expensive. **Cheap and Medium items may enter automatic attrition; Expensive items are activation-only and must have `Auto-use units = —`.**
- `unitPrice` is a positive integer and determines cheapest-first automatic use. One canonical price supports vendor offers and automatic selection.
- `Stack limit` is an exact positive integer, not a range. Parentheses retain the design's allowed range as guidance.
- `Store stock / Trail` is per general store and restocks on explicit Trail departure. Ordinary supplies are unlimited; Camp is two.
- `Auto-use units` is the inclusive deterministic range consumed when a Cheap/Medium definition participates in an automatic trigger. `—` means ineligible. **Expensive items must be `—`** and can only be consumed through deliberate activation (including Camp’s Camp button).
- Every eligible consumed unit removes one point from its derived HUD total.
- Production item sprites live under `Assets/Comestibles`, `Assets/Supplies`, and `Assets/Items`. Definition paths below are `res://` paths and validation requires them to resolve; HUD track icons are `Assets/Icons/Prog.png`, `Fettle.png`, and `Kilter.png`.

### 8.1 Chuck and Camp data

| Definition id | Display name | Track | Price tier | Unit price | Stack limit | Store stock / Trail | Auto-use units | Sprite |
|---|---|---|---|---:|---:|---:|---:|---|
| `apple` | Apple | Prog | Cheap | 3 | 8 | Unlimited | 1-3 | `res://Assets/Comestibles/Apple.png` |
| `bread` | Bread | Prog | Cheap | 3 | 8 | Unlimited | 1-3 | `res://Assets/Comestibles/Bread.png` |
| `beans` | Beans | Prog | Cheap | 3 | 8 | Unlimited | 1-3 | `res://Assets/Comestibles/BeanCan.png` |
| `cabbage` | Cabbage | Prog | Cheap | 3 | 8 | Unlimited | 1-3 | `res://Assets/Comestibles/Cabbage.png` |
| `carrot` | Carrot | Prog | Cheap | 6 | 6 | Unlimited | 1-2 | `res://Assets/Comestibles/Carrot.png` |
| `corn` | Corn | Prog | Cheap | 6 | 6 | Unlimited | 1-2 | `res://Assets/Comestibles/Corn.png` |
| `ham` | Ham | Prog | Medium | 8 | 4| Unlimited | 1-2 | `res://Assets/Comestibles/Ham.png` |
| `peach` | Peach | Prog | Medium | 8 | 4 | Unlimited | 1-2 | `res://Assets/Comestibles/Peach.png` |
| `spam` | SPAM | Prog | Medium | 8 | 4 | Unlimited | 1-2 | `res://Assets/Comestibles/SPAM.png` |
| `tomato` | Tomato | Prog | Medium | 8 | 4 | Unlimited | 1-2 | `res://Assets/Comestibles/Tomato.png` |
| `barley` | Barley | Prog | Medium | 8 | 3 | Unlimited | 1 | `res://Assets/Comestibles/SackOfBarley.png` |
| `salt` | Salt | Prog | Medium | 8 | 3 | Unlimited | 1 | `res://Assets/Comestibles/SackOfSalt.png` |
| `camp` | Camp | None | Expensive | 20 | **1** | **2** | — | `res://Assets/Comestibles/Meal1.png` |

Meal effects, all subject to the §7.6 caps:

| Item | Contribution per ingredient |
|---|---|
| Apple | +1 MxHP |
| Bread | +1 Six Shootin' |
| Beans | +1 Taffyin' |
| Cabbage | +1 High Tailin' |
| Carrot | +10 percentage points Bleed resistance |
| Corn | +10 percentage points Poison resistance |
| Ham | +2 MxHP |
| Peach | +2 Six Shootin' |
| SPAM | +2 High Tailin' |
| Tomato | +2 Taffyin' |
| Barley | +1 Sand |
| Salt | +1 Style |
| Camp | Not an ingredient and has no stat contribution |

All meal effects target every recruited member and use the dual duration **100 Overworld tiles / 4 completed Shootouts**, whichever expires first.

### 8.2 Drink data

All Drinks target one selected recruited member, activate only On Trail in Locations, and last one completed Shootout.

| Definition id | Display name | Price tier | Unit price | Stack limit | Store stock / Trail | Auto-use units | Effect | Sprite |
|---|---|---|---:|---:|---:|---:|---|---|
| `apple_jack` | Apple Jack | Expensive | 15 | 1 | Unlimited | **—** | +4 Sand (high) | `res://Assets/Supplies/Applejack.png` |
| `cider` | Cider | Cheap | 5 | 4 | Unlimited | 1 | +2 Style (low) | `res://Assets/Supplies/Cider.png` |
| `gin` | Gin | Expensive | 15 | 1 | Unlimited | **—** | +4 Style (high) | `res://Assets/Supplies/Gin.png` |
| `sarsaparilla` | Sarsaparilla | Medium | 12 | 2 | Unlimited | 1 | +3 Style and +3 Sand (medium) | `res://Assets/Supplies/Sarsaparilla.png` |
| `whiskey` | Whiskey | Cheap | 5 | 4 | Unlimited | 1 | +2 Sand (low) | `res://Assets/Supplies/Whiskey.png` |

The Drink Style/Sand values are resolved: Apple Jack +4 Sand, Cider +2 Style, Gin +4 Style, Sarsaparilla +3 Style/+3 Sand, Whiskey +2 Sand. They are flat defense-stat contributions, not percentages.

### 8.3 Cigarette data

All Cigarettes target one selected recruited member, activate only On Trail in Locations, and last one completed Shootout.

| Definition id | Display name | Price tier | Unit price | Stack limit | Store stock / Trail | Auto-use units | Effect | Sprite |
|---|---|---|---:|---:|---:|---:|---|---|
| `church_goers` | Church Goers | Medium | 8 | 5 | Unlimited | 1-2 | Numeric Chambers at least Graze | `res://Assets/Supplies/ChurchGoersCigaretters.png` |
| `gold_rush` | Gold Rush | Medium | 8 | 5 | Unlimited | 1-2 | +2 to even Chambers | `res://Assets/Supplies/GoldRush.png` |
| `good_samaritan` | Good Samaritan | Medium | 8 | 5 | Unlimited | 1-2 | +2 to odd/uneven Chambers | `res://Assets/Supplies/GoodSamaritansCigarettes.png` |
| `virginio` | Virginio | Medium | 8 | 5 | Unlimited | 1-2 | First Chamber +3, second -3 | `res://Assets/Supplies/VirginioCigarettes.png` |
| `wild_west` | Wild West | Medium | 8 | 5 | Unlimited | 1-2 | Each numeric Chamber independently rolls 0-3 | `res://Assets/Supplies/WildWestCigarettes.png` |

All Supply-specific choices are resolved. `Supply Feature.md` §12.2 is the canonical completion record; implementation begins from the [Supply Feature Implementation Plan](System%20Design/Iterative/Supply%20Feature%20Implementation%20Plan.md).

### 8.4 Girlie data

All Girlies target every recruited member, activate only On Trail in Locations, and last one completed Shootout.

| Definition id | Display name | Price tier | Unit price | Stack limit | Store stock / Trail | Auto-use units | Effect | Sprite |
|---|---|---|---:|---:|---:|---:|---|---|
| `bare_ankle` | Bare Ankle | Medium | 12 | 1 | Unlimited | 1 | +2 Rifle damage | `res://Assets/Supplies/BareAnkle.png` |
| `curvy_cowgirl` | Curvy Cowgirl | Medium | 12 | 1 | Unlimited | 1 | +2 Revolver damage | `res://Assets/Supplies/CurvyCowgirl.png` |
| `rough_rider` | Rough Rider | Medium | 12 | 1 | Unlimited | 1 | +2 Shotgun damage | `res://Assets/Supplies/RoughRider.png` |
| `saloon_madam` | Saloon Madam | Expensive | 25 | 1 | Unlimited | **—** | +4 to Revolver, Rifle, and Shotgun Lead | `res://Assets/Supplies/SaloonMadam.png` |

The first three map to `damage.lead.rifle`, `damage.lead.revolver`, and `damage.lead.shotgun` respectively, not directly to `weapon.baseDamage`.

### 8.5 Wagon Parts and Tool data

| Definition id | Display name | Track | Price tier | Unit price | Stack limit | Store stock / Trail | Auto-use units | Deliberate effect | Sprite |
|---|---|---|---|---:|---:|---:|---:|---|---|
| `wagon_parts` | Parts | Kilter | Medium | 5 | 4 | Unlimited | 1-2 | None; automatic attrition only | `res://Assets/Supplies/WagonParts.png` |
| `wagon_tools` | Tools | None | Medium | 10 | 2 | Unlimited | — | Repair one wagon-damage level | `res://Assets/Supplies/WagonParts.png` |

Parts and Tools are separate definitions. Carrying Tools must never increase the Kilter number or substitute for Parts during automatic consumption.

### 8.6 Global first-iteration balance knobs

| Knob | Current decision |
|---|---:|
| Prog distance between rolls | 20 actual Overworld tiles |
| Prog roll chance | 50% |
| Fettle first-discovery roll chance | 50% |
| Kilter resolved-Event roll chance | 50% |
| Empty-Prog penalty | 2 effective MxHP to every recruited member per successful trigger |
| Empty-Kilter penalty | +1 wagon-damage level per successful trigger |
| Meal Overworld-distance duration | 100 tiles |
| Meal Shootout duration | 4 completed Shootouts |
| Leisure Shootout duration | 1 completed Shootout |
| Tool repair amount | 1 damage level |
| Camp stack limit | 1 |
| Camp stock per store per Trail | 2 |
| Automatic-consumption feedback duration | 1 second |

## 9. Lifecycle, persistence, and ownership

### 9.1 Lifecycle table

| Boundary | Supply behavior |
|---|---|
| Trail departure | No minimum purchase. Existing unused items remain in Party inventory. Camp offers restock to two per store for the new departure cycle. No supply use occurs merely because the Trail started. |
| On-Trail scene changes | Items, wagon damage, cadence, active buffs, targets, rolled Cylinder changes, and durations persist. Ordinary scene entry is not a trigger by itself. |
| Off-Trail travel | No automatic supply use, no supply attrition, and no supply-distance accumulation. The HUD is hidden. Items remain owned. |
| Trail Return / Town entry | Unused supply items are kept and excluded from resource conversion. Journey injury resets, wagon damage resets to Undamaged, and Supply-sourced meal/Leisure/Kilter buffs/debuffs clear. |
| Abandon Trail | Existing quest-resource loss applies; non-quest supply items are kept. The resulting Town return applies the normal Town recovery/reset once. |
| Vamoose to last Town | Existing money/carried-stack loss may affect supply stacks like other carried items. Town entry repairs wagon damage, resets injury, and clears Supply-sourced buffs/debuffs once. |
| Vamoose to non-Town quest checkpoint | No Town reset is inferred. Surviving supply state continues unless another explicit Town/Trail boundary occurs. |
| New Game | Party inventory and all persistent supply modifiers, wagon damage, cadence, trigger consumption state, and Camp-stock state reset through their canonical owners. |
| Save/Continue | Restore persistent state exactly and recompute derived HUD totals from restored inventory. Do not rerun settled triggers or reroll Wild West results. |

“Supply-sourced buffs/debuffs clear” does not instruct Supplies to erase unrelated Event journey modifiers or equipment. Each source keeps its own lifecycle.

### 9.2 Persistent versus derived state

**Derived, never independently serialized:**

- Prog/Fettle/Kilter HUD totals.
- Cheapest-first ordering when prices/content have not changed.
- Journal and HUD projections.
- Current number of Camps remaining, read from Camp inventory quantity.

**Persistent through canonical owners:**

- Party item stacks and their instance ids.
- Wagon-damage level.
- Active meal/Leisure modifier definitions, source ids, target member keys, and duration counters.
- Wild West's resolved per-Chamber rolls and any other activation-time random result.
- Actual distance progress toward the next Prog roll and meal-distance counters.
- Deterministic RNG state or reproducible seed/counter data needed to prevent reload rerolls.
- Settled Event/chunk/travel trigger identities where the owning system does not already prevent duplication.
- Camp offer quantities per store/departure cycle through Vendors.

Active camp screens, selected-but-unconfirmed ingredients, hover feedback, tweens, and other transient presentation state are not saved.

### 9.3 Item taxonomy

Supply definitions need a dedicated `itemType: "supply"` (or an equally explicit distinct category) rather than reusing minigame `resources` or Shootout `consumable` semantics.

Recommended authored fields:

- `definitionId`, display/name/description/sprite, `stackLimit`, `droppable`.
- `supplyKind`: `chuck`, `drink`, `cigarette`, `girlie`, `parts`, `tools`, or `camp`.
- `supplyTrack`: `prog`, `fettle`, `kilter`, or `none`.
- `autoUseUnits` where eligible.
- Activation context/target/effect/duration data where applicable.
- Canonical vendor `unitPrice`, with store offers referencing the same value.

This category excludes supplies from minigame-resource conversion and Shootout belt assignment. It also allows different automatic and deliberate uses without requiring a fake `combatId`.

## 10. UI and feedback

### 10.1 Supply HUD

The Supply HUD appears in the top left only while **On Trail**, in the Overworld and Locations. It is hidden Off Trail, in Town, and in Shootouts.

Layout:

1. Prog icon, then derived Prog number to its right.
2. Fettle icon, then derived Fettle number.
3. Kilter icon, then derived Parts number.
4. Camp button below the indicators.
5. Current Kilter tier and Camps remaining next to the Camp button.

Additional presentation:

- On automatic use, show the consumed item sprite and signed quantity to the right of the affected supply type, for example `-2 Apple`.
- Float that feedback subtly upward and remove it after **1 second**.
- Hovering a supply type explains its zero-supply penalty. Keyboard/controller focus must expose the same information; hover cannot be the only route.
- The Kilter tier presentation exposes current penalties and Tool repair information.
- Camps remaining is the carried Camp quantity. The Camp button explains disabled states such as no Camp, Off Trail, wrong scene, transition/modal active, or camping already in progress.
- There is no Town/departure preparation summary.

### 10.2 Journal and camping screens

- Inventory shows each supply's track contribution, automatic-use behavior, deliberate effect, target, duration, and canonical price/stack information needed for a decision.
- Drinks/Cigarettes provide a recruited-member selector; Girlies clearly state that all recruited members are affected.
- Tools show current wagon tier and the tier that one repair will produce.
- The Character tab's modifier section shows active Supply buffs for each member, including source, targets, signed effects, and remaining Overworld distance/Shootouts as applicable.
- The camping screen shows available Chuck, selected quantities, the uncapped sum, applicable party-level caps, final meal effects, and both duration limits before Cook.
- No cancellation/refund path appears after Camp has been pressed, matching §5.1.
- All controls work at 640×360 with mouse, keyboard, and standard controller navigation. Long modifier lists scroll rather than shrinking text.

## 11. Integration and transaction boundaries

### 11.1 Ownership

| Concern | Canonical owner/integration |
|---|---|
| Item ownership, stacks, money, recruited targets, injury | `Party` and `InventoryRules` |
| Supply calculations, cheapest-first planning, meal totals, repair planning | One pure Supply rules helper; no UI arithmetic or duplicate ledger |
| Persistent Supply modifier/wagon/cadence state | One Supply domain owner coordinated with Party; no second item ownership store |
| On/Off Trail and Town recovery boundary | `Locations.startTrail()`, `enterTown()`, `trailStateChanged`, and `townEntered` |
| Actual Overworld distance | Existing player-movement tracking; Supplies and OverworldEvents consume it independently |
| First chunk discovery | `GeneratedLocationSession.discover()` / settled `LocationMapBase` arrival, not generation or scene load |
| Event settlement | `Events.closed` with `committed`, `reward_abandoned`, or `encounter_launched`; no per-outcome child triggers |
| Shootout completion | SceneManager's guarded acknowledged result, shared with other Shootout-duration consumers |
| Store stock/prices | `VendorCatalog`/`Vendors`; fixed offers plus an authored per-departure quantity for Camp |
| Save/reset | Existing versioned Party/Vendors/Supply-domain snapshots coordinated only through `SaveGame` and `NewGameCoordinator` |

The implementation may use a small Supply coordinator for cadence and modifier state, but it must not create a second inventory, price list, party roster, or event-outcome ledger.

### 11.2 Atomic commands

At minimum, the domain needs commands equivalent to:

- Automatic supply consumption for a validated trigger id and deterministic roll.
- Leisure activation with item instance id, definition id, and selected target where applicable.
- Camp start, meal preview, and Cook confirmation.
- Tool repair.
- Distance/Shootout duration advancement with exactly-once guards.
- Town reset and New Game reset.

Each command validates current state at execution time. Selection and previews are side-effect free. A failed command consumes no items, changes no modifiers/cadence, allocates no new item ids, and emits no success signals.

The implementation should extend `ItemCatalog`, Party state, Vendors, and save migrations deliberately. Existing out-of-combat Use support for maps must become a general validated item-effect dispatch rather than treating every usable item as a map.

### 11.3 Content validation

Production validation must reject:

- Unknown/duplicate supply ids or invalid supply kinds/tracks.
- Nonpositive stack limits, prices, positive automatic-use ranges, stock quantities, and durations where positive values are required.
- Camp stack limit other than 1 or per-store stock other than 2 for the first-iteration Camp offer.
- Any Expensive definition that is auto-consumable, has a non-`—` automatic-use range, or contributes to Prog/Fettle derived totals/zero checks.
- Cheap/Medium auto-use ranges that are malformed, inverted, or include nonpositive values.
- Non-Chuck items contributing Prog, Tools/Camp contributing Kilter/Prog, or Tools being automatically consumed.
- Unsupported stat paths, invalid resistance-unit conversions, unimplemented Saloon Madam weapon paths, excluded legacy affixes, or invalid `mxHp`/derived-stat authoring.
- Meal contributions without cap data for every supported party level.
- Activation outside On-Trail Locations for Leisure, or Off-Trail automatic consumption.
- Supply items entering minigame-resource conversion, Bank gear storage, or Shootout belt reservations without an explicit new contract.
- Missing sprites without an intentional fallback and missing Event/Location trigger references.

## 12. Acceptance and remaining decisions

### 12.1 Core acceptance scenarios

1. Carrying 3 Apples, 2 Bread, 4 Whiskey, 2 Parts, 1 Tool, and 1 Camp shows Prog 5, Fettle 4, Kilter 2; Camp/Tools do not alter those totals.
2. Off-Trail travel, Event settlement, chunk discovery, and Shootout completion consume no supplies and bank no supply distance.
3. Prog rolls once per 20 valid tiles, never on teleport/return displacement, and spends cheapest items first across split stacks.
4. A partially stocked cheapest item does not cause an unintended extra penalty; the next successful trigger starting at zero applies exactly one penalty.
5. Empty Prog removes exactly 2 effective MxHP from every recruited member per successful roll, respects the floor of 1, and allows further travel.
6. Empty Fettle permits entry into new and previously discovered chunks and applies no stat debuff. No Leisure activation is available without carried items. Revisits and Continue never roll again.
7. Each resolved Event window produces at most one Kilter roll, including sequences, flavor outcomes, abandoned rewards, and accepted encounters. Refused/pending/direct-Shootout flows produce none.
8. Kilter progresses Undamaged → Road-worn → Rattling → Busted and clamps at Busted. One Tool repairs one level; Town repairs all levels.
9. Drinks/Cigarettes affect one chosen recruited member; Girlies and meals affect every recruited member, including the benched fifth.
10. Leisure cannot activate on the Overworld, Off Trail, in Town, or in a Shootout; it consumes no belt space or Move and expires after one completed Shootout of any outcome.
11. Camp consumes exactly one Camp on button press. Cook consumes exact ingredients and grants the capped meal once, without HP/injury recovery.
12. Meal duration expires on the earlier of 100 valid Overworld tiles or 4 completed Shootouts; Town clears all remaining Supply buffs.
13. Same/different-item recasts follow the §7.5 choices, with no duplication from double-click, held input, scene return, or repeated result signals.
14. Wild West independently rolls each numeric Chamber to 0–3 including zero at activation and restores the same results after Save/Continue.
15. Trail Return keeps all supply items and never converts them with minigame resources. Abandon Trail preserves non-quest supplies.
16. Vamoose's Town route performs one recovery/reset; its non-Town checkpoint route does not invent a Town reset.
17. Save/Continue restores wagon damage, active buffs/targets/durations, RNG/cadence, Camp stock, and item stacks exactly, then recomputes HUD totals.
18. New Game clears every Supply domain and returns store/cadence/modifier state to canonical defaults.
19. Every displayed Supply stat bonus has a real consumer and matches Journal/fight values, including the resolved Six Shootin', Taffyin', resistance, and Saloon Madam scopes.
20. HUD feedback, disabled reasons, camping, target selection, Character modifiers, and controller navigation pass the 640×360 acceptance pass.
21. Expensive supplies—including Apple Jack, Gin, and Saloon Madam—never enter automatic consumption, never reduce by attrition, and never appear in Prog/Fettle automatic totals or zero-stock checks. They remain usable as deliberate activations.
22. Cheap/Medium auto-use ranges resolve deterministically, spend cheapest-first, and incomplete cheap stock cascades to the next eligible item without triggering a zero penalty.

### 12.2 Resolved decisions

**Stats prerequisite: satisfied.** Phases 0–6 are implemented and the full unfiltered suite passes 122/122. Supply-specific choices now resolved in §§7–8:

- Kilter base-stat scope, MxHP pre-injury ordering, Style/Sand penalties, and 85% speed floor.
- Meal per-ingredient caps at cooking level; active meal blocks camping.
- Leisure recast replacement and different-item independent stacking.
- Cigarette separate Cylinder layer, 1-based indexing, max-floor priority, and clamp.
- Saloon Madam’s three Lead weapon families.
- Chuck has no Overworld-speed contribution this iteration.
- Price tiers, prices, stack limits, Cheap/Medium auto-use ranges, Drink values, and Expensive activation-only policy.
- Carrot gives +10 percentage points Bleed resistance.
- Reload/Jammed special Chambers do not interact with Cigarette modifiers.
- Wild West independently rolls each numeric Chamber to 0–3 including zero.
- Production Supply sprites are authored under `Assets/`; tables expose their `res://` paths, with `WagonParts.png` serving as the Tools fallback and HUD icons under `Assets/Icons/`.

No Supply gameplay, balance, content, or art decisions remain open. Implementation is complete across Phases 0–5; the complete unfiltered `RunAll` passes 133/133.

All other core-loop, stacking, cap, Kilter, Saloon Madam, and automatic-attrition rules above are decided design rather than implementation status.
