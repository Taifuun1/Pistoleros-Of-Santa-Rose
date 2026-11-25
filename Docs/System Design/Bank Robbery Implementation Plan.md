# Bank Robbery Implementation Plan

**Status: proposal for review (2026-11-25). The former open questions are resolved below; no Bank Robbery code, data, scenes or assets are implemented yet.**

This document turns the Phase B review into an implementation contract for the first main quest, **Bank Robbery**. It covers the quest steps, parallel objectives, the separate quest fund, the herb-trail loop, dialogue-data repair and the missing content/assets. [Canonical quests](../Quests.md) remains the story reference; this document is the implementation plan.

## Review answers first

### Can multiple steps be available at once?

**Not with the current quest runtime.** `Globals/Quests.gd` stores exactly one `current_objective_id` per quest, `completeCurrentObjective()` rejects anything that is not that exact objective, `_validatedQuestState()` enforces a completed prefix, the Quests tab accepts one `current_objective` Dictionary, and `getCurrentMapMarkers()` emits at most one marker per quest.

Supporting herb gathering and horse acquisition in parallel is a **medium-sized core change**, not a Bank Robbery data flag. The recommended model is a small dependency graph:

- Each objective has prerequisite objective ids.
- An objective becomes available when all prerequisites are complete.
- Multiple objectives can be available at once.
- A join objective becomes available only after both parallel branches are complete.
- The prologue remains linear by giving each objective the previous objective as its prerequisite.

This is deliberately a dependency DAG, not arbitrary branching, optional objectives or a second quest engine. The affected runtime pieces are:

- `Data/Quests/QuestDefinition.gd` and `QuestObjectiveDefinition.gd`
- `Globals/Quests.gd` availability/completion/save validation
- `Cutscenes/Cutscene.gd` quest completion API and idempotency
- `Location/Entities/Quest/QuestEncounterTrigger.gd` availability checks
- `UI/Journal/Tabs/QuestsTab.gd` multiple “Next” entries
- `Globals/SaveGame.gd` quest-state version/migration
- `Tests/TestQuests`, `TestQuestsTab`, `TestQuestTriggers`, `TestSaveGame`/`TestSaveRestart`

### How large is the scope?

| Workstream | Size | Why |
|---|---|---|
| Parallel objective dependency model | Medium | Core quest state, save validation, cutscene/trigger queries and map markers change |
| Separate quest fund | Medium | New persistent owner and trail/minigame payout routing; Party money must not be used as the fund |
| Herb trail expedition and Trail Return screen | Large | WFC-generated Locations, deterministic visit/loot state, return UI and conversion |
| Reward/progression integration | Medium | One-time rewards, overflow, Off-Trail blocking and progression projection |
| Dialogue data repair | Medium | Every Bank Robbery actor needs canonical names and positions; prose actions need executable staging |
| Bank Robbery locations, cutscene settings, encounters and art | Large | Only Lazysprings exists; 12 cutscene settings, Snakeflats, the ranch and missing NPC/action art are absent |
| Tests, lint and documentation | Medium | Focused flow, save/restart, reward, UI and asset-lint coverage |

**Recommendation:** treat this as a multi-commit Phase B, not one patch. Land the quest dependency model, fund and trail contract first; then wire the Bank Robbery content; then do the artwork pass. The content/art work should not block the runtime contract, but the quest must not be marked fully implemented until the content requirements below are satisfied.

## Proposed Bank Robbery definition

**Quest id:** `bank_robbery`
**Title:** Bank Robbery
**Sort order:** 1
**Entry:** Start after `pistoleros_regroup` is complete when the player enters Lazysprings.
**Completion:** End at the Lazysprings saloon after the Snakeflats escape. Do not start Jailbreak automatically.

| # | Objective id | Journal text | Prerequisites | Completion |
|---|---|---|---|---|
| 1 | `arrive_in_lazysprings` | Arrive in Lazysprings. | `pistoleros_regroup` completed | Play `ArrivalToLazysprings` |
| 2 | `plan_the_continental_robbery` | Meet the gang at the Lazysprings saloon. | `arrive_in_lazysprings` | Play `TalkAtSaloon` |
| 3 | `raise_robbery_funds` | Gather herbs on the trail and return them to Lazysprings. | `plan_the_continental_robbery` | Complete the herb-trail expedition and confirm the Trail Return; quest fund reaches 200 |
| 4 | `get_horses_from_texas_freedom` | Get horses from Texas Freedom’s ranch. | `plan_the_continental_robbery` | `TexasFreedomRanch` → survive 12 full rounds → `TexasFreedomFightEnd` → `TexasFreedomEscape`; objective completion is the Journal record |
| 5 | `prepare_for_snakeflats` | Meet the gang at the brewery. | `raise_robbery_funds` **and** `get_horses_from_texas_freedom` | Play `BreweryAfterMoney` |
| 6 | `travel_to_snakeflats` | Travel to Snakeflats. | `prepare_for_snakeflats` | Play `ArrivalAtSnakeflats` |
| 7 | `rob_the_snakeflats_bank` | Rob the Snakeflats bank. | `travel_to_snakeflats` | Play `InTheBank`; open the safe and take the haul |
| 8 | `escape_snakeflats` | Fight your way out and escape with the money. | `rob_the_snakeflats_bank` | `OutsideBank` → Sheriff encounter → `AfterFight` → `WGLeavesWithGwyneth` |
| 9 | `return_to_lazysprings` | Return to the Lazysprings saloon. | `escape_snakeflats` | Play `AfterRobberySaloon`; complete the quest |

Objectives 3 and 4 are the parallel fork. Objective 5 is the join. The player may complete the herb fund first, the ranch first, or interleave them. The Journal must show both as current while they are both available.

### Quest target map

| Objective | Target |
|---|---|
| `arrive_in_lazysprings` | Lazysprings |
| `plan_the_continental_robbery` | Lazysprings |
| `raise_robbery_funds` | Generated herb trail (dynamic target) |
| `get_horses_from_texas_freedom` | Texas Freedom Ranch |
| `prepare_for_snakeflats` | Lazysprings |
| `travel_to_snakeflats` | Snakeflats |
| `rob_the_snakeflats_bank` | Snakeflats |
| `escape_snakeflats` | Snakeflats |
| `return_to_lazysprings` | Lazysprings |

Only `Lazysprings` currently resolves in `Data/Overworld/OverworldMapData.tres`. Texas Freedom Ranch and Snakeflats need authored Overworld chunk entries, map manifest regeneration and Location scenes. The herb trail's generated Locations are dynamic, so either give them stable expedition ids that the map can resolve or keep `raise_robbery_funds` targetless until the expedition is active; do not put coordinates in quest data.


## Runtime model changes

### Objective dependencies

Add `prerequisite_objective_ids: Array[String]` to `QuestObjectiveDefinition`. Existing prologue objectives receive the previous objective as their prerequisite, preserving current behavior. Bank Robbery uses the fork/join shown above.

Runtime state becomes:

- completed objective ids;
- available objective ids derived from definitions and completed ids;
- quest status;
- optional quest-fund balance.

Completion changes from “the one current objective” to “an available, incomplete objective.” A compatibility wrapper may keep `completeCurrentObjective()` for callers that only have one available objective, but new content should use `completeObjective(questId, objectiveId)`.

Derived queries:

- `getAvailableObjectiveIds(questId)`
- `isObjectiveAvailable(questId, objectiveId)`
- `getAvailableObjectives(questId)`
- `getCurrentObjectiveId()` remains a compatibility “first available” query
- `getCurrentMapMarkers()` emits every available objective with a target
- `getCurrentObjectiveTarget()` uses deterministic authored order for Vamoose/checkpoint routing

Save validation must accept any subset of objectives that respects prerequisites. Unknown, duplicate and prerequisite-violating objectives are rejected. The quest state format version must bump; old linear prologue saves migrate to the same dependency shape.

### Quests tab

`current_objective` becomes `current_objectives: Array[Dictionary]`. The Next section renders one row per available objective, in authored order, with the existing map action per target. The progress/history section stays completed-objective history.

The Quests tab also gains a **Quest fund** row for Bank Robbery (`Bank Robbery Fund: X / 200`). Completed objectives and objective history remain the sole progression display. Hidden/future objectives must not be exposed, and the tab remains read-only.

### Cutscene and trigger API

- Cutscene quest shots call `completeObjective()` and keep the existing replay-idempotency behavior.
- `QuestEncounterTrigger` uses `isObjectiveAvailable()`; the ranch and herb content can both be live while either branch is incomplete.
- The join objective is unavailable until both branch objectives are complete.
- No trigger may infer availability from a local flag or from `Party.money`.

## Economy: Party money, quest fund and rewards

### Starting money

`Party.money` starts at **25**, not 1000. This is the canonical first-pass New Game balance for this plan and must update the Party baseline and reset tests.

### Separate Bank Robbery fund

Add a dedicated persistent owner such as `Globals/QuestFund.gd`; do not store the fund in `Party.money`, `PokerMoney`, or an ad-hoc scene node.

Suggested API:

- `getFund(questId) -> int`
- `addFromTrailLoot(questId, amount, sourceId) -> Dictionary`
- `spend(questId, amount) -> Dictionary`
- `exportState()` / `importState()` / `resetForNewGame()`

The fund is saved with the session and reset by New Game. It is not carried inventory and cannot be spent through the vendor UI.

### Herb trail loop

This is the Bank Robbery implementation of `raise_robbery_funds`:

1. From Lazysprings, the player uses the Trail departure while `raise_robbery_funds` is available.
2. A Trail expedition seeds a small set of herb Locations in nearby Overworld chunks around Lazysprings. First pass: three Locations.
3. Those Locations use the same WFC generation pipeline and Location construction pattern as Clearwater Grove (`LocationMap`, `LocationGeneration`, `WFCChunkGenerator`, shared WFC inputs), with Bank Robbery-specific herb content and seeds.
4. The player chooses which Locations to enter and how much to explore. There is no forced order and no requirement to clear every seeded Location.
5. Herb content produces **quest-specific loot** through the new Bank Robbery herb minigame. Bear Hunt and Gold Rush are later-quest minigames and are not part of this fund.
6. The player returns to Lazysprings. A new **Trail Return** screen shows the expedition loot.
7. Quest-specific loot is converted to Bank Robbery fund currency. Normal loot remains Party loot. The conversion is applied only when the player confirms the return screen.
   - First-pass conversion: one herb/quest-loot unit = one fund unit.
   - Quest loot carries its `quest_id`; Trail Return routes tagged loot to that quest fund and everything else to Party.
8. If the fund is still below 200, the player can leave on another expedition; cleared Locations stay cleared and newly seeded Locations use a deterministic next seed.
9. `raise_robbery_funds` completes after the confirmed Trail Return when the fund reaches 200. Further Bank Robbery quest-specific loot continues to the quest fund unless a later cap is authored.

The expedition seed, generated Location ids, visited/cleared state and pending Trail Return loot must be saved. A restart must not reroll the same expedition or duplicate its payout. The Trail Return screen must apply its result exactly once and must not be reopenable as a second payout. Trigger it on Lazysprings return while this quest expedition has pending loot; do not show it for unrelated Towns or ordinary Trails.

### Fund target and sources

First-pass target: **200**, stored in the Bank Robbery quest/fund definition rather than in a cutscene or minigame script.

- Bank Robbery fund money comes only from Bank Robbery trail/minigame rewards.
- Non-quest loot from the expedition and all other income go to the Party pool.
- Existing `Locations.minigamePoints` remains score/session data; it must not be converted directly into fund money.
- Bear Hunt and Gold Rush are not wired to this fund; they belong to later quests.
- Poker is available at all Towns and uses a limited wager from Party money. It does not feed the Bank Robbery fund.
- Off Trail, minigame/trail payouts and conversions are blocked by the same reward gate as other rewards.

### Quest rewards

- No objective completion grants money except `rob_the_snakeflats_bank`.
- `rob_the_snakeflats_bank` grants **500 Party money**.
- `raise_robbery_funds` grants no money reward; it completes when the separate fund reaches 200 after Trail Return.
- `get_horses_from_texas_freedom` completes the objective and appears in Journal history.
- Quest completion grants no second money payout.
- Any future item/resource reward must be authored, validated, idempotent and blocked Off Trail.

Reward application must be transactional with objective completion and save-safe. If the party inventory cannot accept an item, the reward returns an overflow result and the quest/objective state must not claim a different outcome than the inventory actually received.


## Dialogue data repair

The Bank Robbery cutscene scripts are not executable as-is.

### Actor names and positions

- Normalize every actor name to its canonical full name:
  - `Gwyneth` → `Gwyneth Remington`
  - `Walker` → `Walker Langley`
  - `Morrison` → `Morrison Branson`
  - `Manuel` → `Manuel Cárdenas`
- Add an explicit `position` for every actor in every Bank Robbery cutscene. The cutscene loader assigns `actorData.position`; missing values are not valid content.
- Keep `type` consistent with the animation registry. Missing `Other` actors need authored actor data or an explicit reuse decision.

### Convert prose actions into staged shots

`Cutscene.advanceScene()` currently has no `"action"` branch, so every Bank Robbery action shot is a no-op. The action descriptions must become executable `move`, `animation` and `particles` shots. Examples:

| Cutscene | Current prose | Required staging |
|---|---|---|
| `OutsideBank` | Sheriff and Law Keeper walk in | `move` both actors into frame |
| `OutsideBank` | Gwyneth draws her gun | `animation` shot using Gwyneth’s revolver draw |
| `OutsideBank` | Deputies arrive | `move` additional lawgiver actors into position |
| `AfterFight` | Wyatt shoots the hats off | `animation` shot plus staged hat/prop reaction |
| `AfterFight` | Wyatt grabs Gwyneth | `move` Wyatt and Gwyneth together and hold the pose |
| `InTheBank` | The safe explodes | `particles` shot plus a safe/vault prop and reaction positions |
| `WGLeavesWithGwyneth` | Walker walks out of the bank | `move` Walker from the bank entrance to the group |

Do not keep an `action` shot that only contains a description if the intent is visible cutscene motion. If an `action` fallback remains, it must be explicitly non-visual and must not be used for these beats.

## Required content and assets

### Direct sprites and animations

**Present:** Walker, Gwyneth, Aiyana, Manuel, Morrison and Wyatt have sprite sheets and registry entries. `Deputy` exists as a rifle Bobtail Guard and can temporarily stand in for a lawgiver.

**Missing direct character assets:**

- **Texas Freedom** — no `Assets/Characters/Named People/Texas Freedom`, no `Data/Actors/Named People/TexasFreedom.gd`, no registry entry.
- **Snakeflats Sheriff** — no actor data, registry entry, or unique art.
- **Law Keeper** — no actor data or registry entry; `Deputy` reuse is the first-pass fallback.
- **Bank Assistant** — no actor data, registry entry, or civilian sprite.
- **Player Location actor** — currently uses legacy test/Walker placeholder sheets; this is existing placeholder debt, not a Bank Robbery blocker.

**Missing scripted animation/effects:** no Bank Robbery cutscene contains `animation`, `move` or `particles` shots. The prose actions above need authored staging. There is no bank-safe art, horse art, herb art, brewery prop set or explosion particle asset. `Assets/Tools/Dynamite.png` exists; `LazyspringsBank.tscn` uses a Mirror sprite as its vault and is not a bank-robbery safe.

### Cutscene setting scenes

All 12 Bank Robbery data scripts reference settings under:

```text
res://Location/Locations/Bank Robbery/<location>/<PascalCase>.tscn
```

No `Location/Locations/Bank Robbery/` content folder exists, and there are no matching cutscene settings. The 12 requested locations are:

1. Arrival to Lazysprings
2. Talk at the saloon for next steps
3. Talk at Texas Freedoms ranch
4. End of fight with Texas Freedom
5. After escaping Texas Freedoms ranch
6. Talk at the brewery once the money is gathered
7. Arrival at Snakeflats
8. In the bank
9. Outside the bank
10. After the fight
11. WG leaves with Gwyneth
12. Talk at Lazysprings saloon after the robbery

### Gameplay Locations

- **Lazysprings** exists and has a saloon, vendor doors and a bank interior.
- **Snakeflats** does not exist as a Location or map manifest entry.
- **Texas Freedom Ranch** does not exist as a Location or map manifest entry.
- **Brewery / herb area** is not authored as a gameplay Location.
- The Overworld manifest currently contains only Lazysprings, Clearsprings, Clearwater Grove, Twin Creek Mines, Donnafolk Caves, Gold Run and Bandit Camp.
- New static Location ids need chunk scripts, map manifest regeneration, `pregenerated`/`isTown` flags and resume/vendor ownership decisions.
- The herb trail's WFC Locations are expedition-scoped; their ids, seeds and cleared state need a save contract independent of the static map manifest.


## Implementation sequence

### B1 — Core quest model

1. Add prerequisite ids to objective definitions and the Bank Robbery definition.
2. Refactor `Quests` to derive available objectives and complete any available objective.
3. Preserve the linear prologue through explicit prerequisites.
4. Bump the quest save format and validate prerequisite-respecting state.
5. Update cutscene and quest-encounter callers.
6. Update map-marker and objective-query APIs.
7. Add `TestQuests` coverage for fork/join availability, out-of-order rejection, idempotency and save migration.

### B2 — Economy, fund and Journal

1. Set the Party starting money baseline to 25.
2. Add the dedicated quest-fund owner and save/reset integration.
3. Add the Trail expedition state: seed, generated Location ids, visited/cleared state and pending Trail Return loot.
4. Add the Trail Return confirmation path; apply quest loot to the fund and normal loot to Party exactly once.
5. Add the new Bank Robbery herb minigame and quest-specific loot conversion.
6. Add 500 Party money as the only Bank Robbery objective money reward.
7. Add Journal Quests-tab rendering for multiple Next objectives and the fund balance.
8. Cover Off-Trail blocking, capacity overflow, duplicate completion, fund persistence and New Game reset.

### B3 — Bank Robbery content

1. Repair names and positions across the 12 cutscene scripts.
2. Convert prose actions into move/animation/particles shots.
3. Author the 12 cutscene setting scenes.
4. Author Lazysprings herb/brewery interactions and the separate Texas Freedom Ranch and Snakeflats Locations.
5. Author three nearby WFC herb Locations using the Clearwater Grove generation pipeline, with a deterministic expedition seed and clear/visited state.
6. Add the Trail Return screen and Lazysprings return trigger.
7. Add the Texas Freedom mini-boss encounter with a `survive_rounds: 12` win condition and the Sheriff encounter, using the existing full-round condition.
8. Add the quest-entry trigger, sequential/parallel triggers and join checks.
9. Add quest shots to the cutscenes.
10. Regenerate the Overworld map manifest and wire the new map targets.

### B4 — Art/content pass

1. Author or explicitly approve placeholder reuse for Texas Freedom, the Sheriff, the Law Keeper and the Bank Assistant.
2. Add the bank safe, horses, herbs, brewery props and explosion/staging effects.
3. Fill missing cutscene blocking and action animations.
4. Decide whether the Player Location placeholder art is part of this pass or remains separate debt.

### B5 — Tests and documentation

- Quest definition/order/prerequisite tests.
- Parallel completion in both orders and join gating.
- Quest fund only from the Bank Robbery herb trail/minigame; normal loot to Party; Off-Trail blocking.
- Trail Return applies loot exactly once; restart mid-expedition does not reroll or duplicate.
- `rob_the_snakeflats_bank` pays 500 once; no other objective pays money.
- Journal shows multiple Next objectives and the 200 fund balance; objective history is the progression display.
- Save/restart mid-quest, New Game reset and legacy save migration.
- Cutscene setting, actor-name, actor-position, action-shot and map-target lint.
- Full Lazysprings → parallel fork → herb trail → brewery → Snakeflats → Lazysprings Bank Robbery flow.
- Update `Docs/Quests.md`, `Testing.md`, this plan, `Next Steps Implementation Plan.md`, `Implementation Gaps.md` and the Journal/Quests design doc.

## Acceptance criteria for the first playable pass

- Bank Robbery starts once after Pistoleros Regroup and never starts from a synthetic follow-up.
- Objectives 3 and 4 can be completed in either order or interleaved.
- Objective 5 is locked until both branch objectives are complete.
- The Bank Robbery fund is separate from Party money and is funded only by the herb trail/Bank Robbery minigame.
- Party starts with 25 money.
- The bank robbery objective pays exactly 500 Party money; no other Bank Robbery objective completion pays money.
- `get_horses_from_texas_freedom` completes visibly in objective history.
- The Texas Freedom fight ends after surviving 12 full rounds and advances the ranch objective.
- The quest is idempotent: replaying a cutscene or duplicate result cannot double-complete an objective, double-pay 500, or duplicate Trail Return loot.
- Rewards, minigame payouts and Trail Return conversions are blocked Off Trail.
- The dialogue data has canonical names, positions and executable staging for every action beat.
- Content lint fails if a wired Bank Robbery setting, actor, encounter or map target is missing.

## Resolved review decisions

1. **Fund direction:** Bank Robbery herb-trail/minigame earnings go to the Bank Robbery fund; other earnings, such as Shootout or Event loot, go to the Party fund.
2. **Fund target:** 200.
3. **Minigame scope:** Bear Hunt and Gold Rush belong to later quests; Bank Robbery has new herb minigame content. Poker is available at all Towns and allows a limited wager from Party funds, with a chance to win or lose money; it does not feed the quest fund.
4. **Location/content authoring:** Snakeflats, Texas Freedom Ranch and the herb/brewery content will be authored before implementation.
5. **NPC art:** unique art for Texas Freedom, the Sheriff, the Law Keeper and the Bank Assistant will be authored before implementation.
6. **Ranch outcome:** Texas Freedom is a mini-boss fight. The objective is to survive 12 full rounds, using the existing `survive_rounds` win condition.
