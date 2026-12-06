# Bank Robbery Implementation Plan

**Status: active implementation plan (revised 2026-12-05). The core quest dependency model is implemented: `prerequisite_objective_ids`, availability derived from completed ids, fork/join completion, quest save format version 2 with version-1 migration, one marker per targeted available objective, and the authored data-only `bank_robbery` definition in `Data/Quests/Definitions/BankRobbery.tres`. The fund, trail expedition, Trail Return UI, production content wiring and gameplay Locations are not implemented, and the existing Bank Robbery cutscene data is unrepaired; the character art, herb art and bank safe are authored (see [Required content and assets](#required-content-and-assets)).**

This document turns the Phase B review into an implementation contract for the first main quest, **Bank Robbery**. It covers the quest steps, parallel objectives, the separate quest fund, the herb-trail loop, dialogue-data repair and the missing content/assets. [Canonical quests](../Quests.md) remains the story reference; this document is the implementation plan.

## Review answers first

### Can multiple steps be available at once?

**Yes in the domain and Map APIs; the single-row Journal projection remains until multiple Next rows are implemented.** `Globals/Quests.gd` stores completed objective ids and derives every available objective from the prerequisite graph. `completeObjective()` accepts any available objective, `getAvailableObjectives()` and `isObjectiveAvailable()` expose the full set, and `getCurrentMapMarkers()` emits one marker per targeted available objective. The Quests tab still consumes the first-available `current_objective` projection.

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
| Herb trail expedition and Trail Return screen | Large | Temporary WFC-generated Locations that disappear when the Trail ends, deterministic visit/loot state, return UI and conversion |
| Reward/progression integration | Medium | One-time rewards, overflow, Off-Trail blocking and progression projection |
| Dialogue data repair | Medium | Every Bank Robbery actor needs canonical names, positions and speaker labels (`????` before the Wyatt Garrett reveal); prose actions need executable staging |
| Bank Robbery locations, cutscene settings, encounters and art | Large | Only Lazysprings exists; 12 cutscene settings, Snakeflats and the ranch are absent, and the authored NPC/herb art still needs actor data, registry entries and gameplay wiring plus action staging |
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

Objectives 3 and 4 are the parallel fork. Objective 5 is the join. The player may complete the herb fund first, the ranch first, or interleave them. The domain and Map APIs expose both while they are available; the current single-row Journal shows the first and must add multiple Next rows before this quest ships.

### Quest target map

| Objective | Target |
|---|---|
| `arrive_in_lazysprings` | Lazysprings |
| `plan_the_continental_robbery` | Lazysprings |
| `raise_robbery_funds` | Generated herb trail (no Journal map marker — the Locations are expedition-scoped) |
| `get_horses_from_texas_freedom` | Texas Freedom Ranch |
| `prepare_for_snakeflats` | Lazysprings |
| `travel_to_snakeflats` | Snakeflats |
| `rob_the_snakeflats_bank` | Snakeflats |
| `escape_snakeflats` | Snakeflats |
| `return_to_lazysprings` | Lazysprings |

Only `Lazysprings` currently resolves in `Data/Overworld/OverworldMapData.tres`. Texas Freedom Ranch and Snakeflats need authored Overworld chunk entries, map manifest regeneration and Location scenes. The herb trail's generated Locations are dynamic and temporary: they exist only while the expedition is active and **disappear when the Trail is finished**, so they never become permanent map manifest entries. They also get **no marker on the Journal's Map tab**: `raise_robbery_funds` carries no `map_target_id`, so `getCurrentMapMarkers()` emits nothing for it (no quest badge, no "Show on map" navigation) and the Quests tab shows no map action. The Locations themselves still exist out in the Overworld trail — the player finds them by exploring — and because they are not manifest Locations they get no POI marker on that map either. Do not put coordinates in quest data. The current definition therefore authors `Lazysprings` targets only and leaves the herb trail, the ranch and Snakeflats targetless until their manifest entries exist; production lint rejects any authored target that does not resolve.


## Runtime model changes

### Objective dependencies

Add `prerequisite_objective_ids: Array[String]` to `QuestObjectiveDefinition`. Existing prologue objectives receive the previous objective as their prerequisite, preserving current behavior. Bank Robbery uses the fork/join shown above.

Runtime state becomes:

- completed objective ids;
- available objective ids derived from definitions and completed ids;
- quest status;
- optional quest-fund balance.

Completion is now “an available, incomplete objective” rather than “the one current objective.” `completeCurrentObjective()` remains as a compatibility wrapper for callers that only have one available objective; new content uses `completeObjective(questId, objectiveId)`.

Derived queries:

- `getAvailableObjectiveIds(questId)`
- `isObjectiveAvailable(questId, objectiveId)`
- `getAvailableObjectives(questId)`
- `getCurrentObjectiveId()` remains a compatibility “first available” query
- `getCurrentMapMarkers()` emits every available objective with an authored target; an objective without one (the generated herb trail) emits no marker, so `UI/Journal/Tabs/MapTab.gd` draws no quest badge for it
- `getCurrentObjectiveTarget()` uses deterministic authored order for Vamoose/checkpoint routing

Save validation must accept any subset of objectives that respects prerequisites. Unknown, duplicate and prerequisite-violating objectives are rejected. The quest state format version must bump; old linear prologue saves migrate to the same dependency shape.

### Quests tab

**B2 planned change:** `current_objective` becomes `current_objectives: Array[Dictionary]`. The Next section renders one row per available objective, in authored order, with the existing map action per target. The herb-trail objective has no authored target, so its row shows no map action. The progress/history section stays completed-objective history. Until then, `current_objective` contains the first available objective and the tab renders one Next row.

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
2. A Trail expedition seeds a small set of herb Locations in nearby Overworld chunks around Lazysprings. First pass: three Locations. They are expedition-scoped: they exist only while that Trail is active and disappear when it is finished.
3. Those Locations use the same WFC generation pipeline and Location construction pattern as Clearwater Grove (`LocationMap`, `LocationGeneration`, `WFCChunkGenerator`, shared WFC inputs), with Bank Robbery-specific herb content and seeds. They are not marked on the Journal's Map tab (no quest badge, no Quests-tab map action); the player finds them by exploring the trail.
4. The player chooses which Locations to enter and how much to explore. There is no forced order and no requirement to clear every seeded Location.
5. Herb content produces **quest-specific loot** through the new Bank Robbery herb minigame. Bear Hunt and Gold Rush are later-quest minigames and are not part of this fund.
6. The player returns to Lazysprings. A new **Trail Return** screen shows the expedition loot.
7. Quest-specific loot is converted to Bank Robbery fund currency. Normal loot remains Party loot. The conversion is applied only when the player confirms the return screen.
   - First-pass conversion: one herb/quest-loot unit = one fund unit.
   - Quest loot carries its `quest_id`; Trail Return routes tagged loot to that quest fund and everything else to Party.
8. If the fund is still below 200, the player can leave on another expedition. The previous expedition's Locations disappeared with its finished Trail, so each new expedition seeds a fresh set of three Locations from the deterministic next seed; visited/cleared state never carries over between expeditions.
9. `raise_robbery_funds` completes after the confirmed Trail Return when the fund reaches 200. Further Bank Robbery quest-specific loot continues to the quest fund unless a later cap is authored.

The active expedition's seed, generated Location ids, visited/cleared state and pending Trail Return loot must be saved. A restart must not reroll the same expedition or duplicate its payout. Ending the Trail finishes the expedition: its generated Locations are removed from the world, their recorded ids and cleared state are discarded, and the next expedition reseeds from the next deterministic seed. The Trail Return screen must apply its result exactly once and must not be reopenable as a second payout. Trigger it on Lazysprings return while this quest expedition has pending loot; do not show it for unrelated Towns or ordinary Trails.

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
- The **Law Keeper is Wyatt Garrett** — the same character, actor data and sprite. Merge the duplicate `Law Keeper` and `Wyatt Garrett` actor entries in `OutsideBank` and `AfterFight` into one `Wyatt Garrett` actor and give the Law Keeper's lines to Wyatt Garrett; nothing in data or art may declare a separate Law Keeper character.
- Add an explicit `position` for every actor in every Bank Robbery cutscene. The cutscene loader assigns `actorData.position`; missing values are not valid content.
- Keep `type` consistent with the animation registry. Remaining `Other` actors (Snakeflats Sheriff, Bank Assistant) need authored actor data or an explicit reuse decision; the Law Keeper is already resolved as Wyatt Garrett.

### Speaker labels and the Wyatt Garrett reveal

Cutscene dialog currently renders only its text (`UI/Dialog/Dialog.gd::setDialog(text)` takes no speaker), so dialog shots gain an optional `speaker` label that defaults to the actor's canonical name, shown above the text.

Wyatt Garrett is the Law Keeper in disguise, so his **pre-reveal** lines display `????` while the actor stays `Wyatt Garrett` — same actor entry and sprite, so staging, animation and the cutscene actor list are unchanged:

- `OutsideBank`: every Wyatt dialog line is labelled `????` (his only line there is "...Hmmm...").
- `AfterFight`: lines stay `????` until the introduction line ("And you wouldn't be far from the truth. I'm Wyatt Garrett, the Deputy Marshal of the Midwest Law."); from that line on the label is `Wyatt Garrett`.
- The `Law Keeper` label never reaches the screen, and no cutscene declares a separate Law Keeper actor.

The label is presentation only and must be authored per shot; it never changes the actor name used for lookups, staging or animation selection, and it must not be derived at runtime from cutscene order or a quest flag.

### Convert prose actions into staged shots

`Cutscene.advanceScene()` currently has no `"action"` branch, so every Bank Robbery action shot is a no-op. The action descriptions must become executable `move`, `animation` and `particles` shots. Examples:

| Cutscene | Current prose | Required staging |
|---|---|---|
| `OutsideBank` | The Sheriff and Wyatt Garrett (the Law Keeper) walk in | `move` the Sheriff and Wyatt Garrett into frame |
| `OutsideBank` | Gwyneth draws her gun | `animation` shot using Gwyneth’s revolver draw |
| `OutsideBank` | Deputies arrive | `move` additional lawgiver actors into position |
| `AfterFight` | Wyatt shoots the hats off | `animation` shot plus staged hat/prop reaction |
| `AfterFight` | Wyatt grabs Gwyneth | `move` Wyatt and Gwyneth together and hold the pose |
| `InTheBank` | The safe explodes | `particles` shot plus a safe/vault prop and reaction positions |
| `WGLeavesWithGwyneth` | Walker walks out of the bank | `move` Walker from the bank entrance to the group |

Do not keep an `action` shot that only contains a description if the intent is visible cutscene motion. If an `action` fallback remains, it must be explicitly non-visual and must not be used for these beats.

## Required content and assets

### Direct sprites and animations

**Present:** Walker, Gwyneth, Aiyana, Manuel, Morrison and Wyatt have sprite sheets and registry entries. `Deputy` exists as a rifle Bobtail Guard and can temporarily stand in for a lawgiver. The **Law Keeper is Wyatt Garrett** and uses that same sprite and actor entry, so no separate Law Keeper asset exists or is needed.

**Authored art that is not wired yet** (sheets exist, but there is no `Data/Actors` file or registry entry, so the actor still draws nothing when spawned by name):

- **Texas Freedom** — `Assets/Characters/Named People/Texas Freedom/`: Idle, Idle Rifle, Draw Rifle, Run, Walk, Push Hat and Tip.
- **Snakeflats Sheriff** — `Assets/Characters/Unnamed People/Snakeflats Sheriff/`: Idle Revolver, Draw Revolver, Run and Walk.
- **Bank Assistant** — `Assets/Characters/Unnamed People/Bank Assistant/`: Idle only.

**Missing direct character assets:**

- **Texas Freedom** — art is done; needs `Data/Actors/Named People/TexasFreedom.gd` and an `ActorAnimationRegistry` entry (cutscenes animate through the registry only).
- **Snakeflats Sheriff** — art is done; needs actor data and a registry entry.
- **Bank Assistant** — art is done (Idle only); needs actor data and a registry entry, and its sheet must grow if more states are staged.
- **Player Location actor** — currently uses legacy test/Walker placeholder sheets; this is existing placeholder debt, not a Bank Robbery blocker.

**Missing scripted animation/effects:** no Bank Robbery cutscene contains `animation`, `move` or `particles` shots. The prose actions above need authored staging.

**Authored props and herb art:** the bank safe is `Assets/Indoor Objects/Safe.png`, and the herb interactables are authored in `Assets/Interactables/`: `GoldenAlexander.png` (12×12, with `GoldenAlexanderShake`/`GoldenAlexanderSway` already referenced by `Animations/Locations/Flowers/GoldenAlexanderAnimations.tscn`), `BeeBalm.png`, `StJohnsWort.png` and `Yarrow.png` (all 12×12), plus 24×24 versions of the three herbs under `Assets/Quests/`. `Assets/Tools/Dynamite.png` exists. None of this art has item data, minigame, quest or loot wiring yet. Horse art and the explosion/particles asset are still missing, brewery prop art is not required, and the Lazysprings bank vendor room has no vault prop yet, so it is not a robbery-ready bank.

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
- The herb trail's WFC Locations are expedition-scoped and temporary: they exist only while their Trail is active and disappear when it is finished. Only the active expedition's ids, seeds and cleared state need a save contract, independent of the static map manifest; nothing about them is added to `OverworldMapData.tres`.


## Implementation sequence

### B1 — Core quest model

**Status: ✅ implemented (2026-12-05).** `QuestObjectiveDefinition.prerequisite_objective_ids`, DAG validation (unknown/self/repeated prerequisites, a required entry objective, cycles) and `prerequisitesMet()`/`availableObjectiveIds()` are in place; `Globals/Quests.gd` derives the available set, completes any available objective through `completeObjective()` (keeping `completeCurrentObjective()` as the first-available compatibility wrapper), publishes one marker per targeted available objective and stores only completed ids. The snapshot is format version 2 with version-1 linear migration. The prologue chain is explicit, `Data/Quests/Definitions/BankRobbery.tres` authors the nine objectives with the fork/join prerequisites, cutscene shots/cutscene gating/the encounter trigger/SceneManager use the new API, and `Tests/TestQuests` covers DAG validation, fork/join availability in both orders, out-of-order rejection, idempotency, active mid-fork restore, compatibility behavior and migration. The authored definition carries `Lazysprings` targets only; the ranch, Snakeflats and generated herb trail stay targetless until B3 adds their manifest entries.

1. ✅ Add prerequisite ids to objective definitions and the Bank Robbery definition.
2. ✅ Refactor `Quests` to derive available objectives and complete any available objective.
3. ✅ Preserve the linear prologue through explicit prerequisites.
4. ✅ Bump the quest save format and validate prerequisite-respecting state.
5. ✅ Update cutscene and quest-encounter callers.
6. ✅ Update map-marker and objective-query APIs.
7. ✅ Add `TestQuests` coverage for fork/join availability, out-of-order rejection, idempotency and save migration.

#### B1 documentation, comments, and test alignment plan

Scope this maintenance pass to the implemented B1 dependency model and its directly related docs/tests. The runtime exposes every available objective to domain queries and Map markers, while the Journal projection and Quests tab intentionally still show only the first available objective until B2. Do not implement B2–B4 features or fix unrelated vendor-content failures in this pass.

1. **Documentation:** update `Docs/Quests.md`, `Journal/Quests.md`, `Content and Balance Catalog.md`, `Narrative and Session Coherence.md`, `System Coherence.md`, `Implementation Gaps.md`, `Next Steps Implementation Plan.md`, `First Steps Implementation Plan.md`, and `Testing.md`. Describe the data-only Bank Robbery definition, prerequisite DAG, primary completion/availability APIs, version-2 persistence, and first-available Journal projection accurately. Keep historical implementation stages labeled as history rather than presenting their old state as current.
2. **Comments:** in touched source and test files, explain durable behavior and non-obvious invariants. Move phase/commit chronology out of code comments and retain parameter structure notes for untyped collection parameters.
3. **Tests:** use `completeObjective()` and `isObjectiveAvailable()` for primary-path coverage in `TestQuests`, `TestQuestTriggers`, `TestEncounterFlow`, `TestOverworldMapTab`, `TestSaveGame` and `TestSaveRestart`; keep focused checks for the first-available compatibility APIs; cover active mid-fork save/restore and inconsistent active/completed snapshot statuses without changing production behavior.
4. **Validation:** run only `TestQuests`, `TestQuestTriggers`, `TestEncounterFlow`, `TestOverworldMapTab`, `TestSaveGame`, `TestSaveRestart`, and `TestContentLint`. Record the observed results in `Testing.md`; do not claim a full-suite run or unrelated fixes.

**Outcome: completed (2026-12-05).** The scoped documentation, durable comments and focused tests are aligned. All seven planned suites pass; see `Testing.md` for the exact validation record. This maintenance pass changed no production behavior.

### B2 — Economy, fund and Journal

1. Set the Party starting money baseline to 25.
2. Add the dedicated quest-fund owner and save/reset integration.
3. Add the active Trail expedition state (seed, generated Location ids, visited/cleared state and pending Trail Return loot), and discard it when the Trail ends so the generated Locations disappear.
4. Add the Trail Return confirmation path; apply quest loot to the fund and normal loot to Party exactly once.
5. Add the new Bank Robbery herb minigame and quest-specific loot conversion.
6. Add 500 Party money as the only Bank Robbery objective money reward.
7. Add Journal Quests-tab rendering for multiple Next objectives and the fund balance.
8. Cover Off-Trail blocking, capacity overflow, duplicate completion, fund persistence and New Game reset.

### B3 — Bank Robbery content

1. Repair names, positions and speaker labels across the 12 cutscene scripts (`????` for Wyatt Garrett before his introduction).
2. Convert prose actions into move/animation/particles shots.
3. Author the 12 cutscene setting scenes.
4. Author Lazysprings herb/brewery interactions and the separate Texas Freedom Ranch and Snakeflats Locations.
5. Author three nearby WFC herb Locations using the Clearwater Grove generation pipeline, with a deterministic expedition seed and clear/visited state, and remove them from the world when the Trail is finished.
6. Add the Trail Return screen and Lazysprings return trigger.
7. Add the Texas Freedom mini-boss encounter with a `survive_rounds: 12` win condition and the Sheriff encounter, using the existing full-round condition.
8. Add the quest-entry trigger, sequential/parallel triggers and join checks.
9. Add quest shots to the cutscenes.
10. Regenerate the Overworld map manifest and wire the new map targets; the herb-trail objective deliberately carries no map target, so the Journal's Map tab shows no badge for it.

### B4 — Art/content pass

1. Wire the authored Texas Freedom, Snakeflats Sheriff and Bank Assistant sprites: add `Data/Actors` files and animation-registry entries (the sheets already exist). The Law Keeper needs no art: he is Wyatt Garrett and uses Wyatt's existing sprite.
2. Add the missing horse art and explosion/staging effects. Herb art (`Assets/Interactables/` plus the 24×24 `Assets/Quests/` variants) and the bank safe (`Assets/Indoor Objects/Safe.png`) are authored; no brewery prop art is required.
3. Fill missing cutscene blocking and action animations.
4. Decide whether the Player Location placeholder art is part of this pass or remains separate debt.

### B5 — Tests and documentation

- Quest definition/order/prerequisite tests.
- Parallel completion in both orders and join gating.
- Quest fund only from the Bank Robbery herb trail/minigame; normal loot to Party; Off-Trail blocking.
- Trail Return applies loot exactly once; restart mid-expedition does not reroll or duplicate.
- Ending the Trail removes the generated herb Locations, discards their ids/cleared state, and the next expedition reseeds without reusing them.
- Every Bank Robbery cutscene declares Wyatt Garrett once; no cutscene carries a separate Law Keeper actor.
- Wyatt Garrett's pre-reveal dialog is labelled `????` and switches to his name at the introduction line; the `Law Keeper` label never renders.
- `rob_the_snakeflats_bank` pays 500 once; no other objective pays money.
- Journal shows multiple Next objectives and the 200 fund balance; objective history is the progression display.
- The Journal's Map tab renders no quest badge for the herb-trail objective, and its Quests row has no map action.
- Save/restart mid-quest, New Game reset and legacy save migration.
- Cutscene setting, actor-name, actor-position, action-shot, speaker-label and map-target lint; a herb-trail objective that carries a map target fails.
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
- Generated herb-trail Locations exist only while their expedition is active and disappear when the Trail is finished; a later expedition never reuses them.
- Generated herb-trail Locations exist out on the Overworld but carry no badge on the Journal's Map tab: `raise_robbery_funds` has no map target or marker, and its Quests row has no map action.
- The Law Keeper is Wyatt Garrett — the same actor data and sprite — and no cutscene declares a separate Law Keeper character.
- Wyatt Garrett's dialog is labelled `????` until he introduces himself as Deputy Marshal, then by name; the Law Keeper label never appears.
- The dialogue data has canonical names, positions and executable staging for every action beat.
- Content lint fails if a wired Bank Robbery setting, actor, encounter or map target is missing.

## Resolved review decisions

1. **Fund direction:** Bank Robbery herb-trail/minigame earnings go to the Bank Robbery fund; other earnings, such as Shootout or Event loot, go to the Party fund.
2. **Fund target:** 200.
3. **Minigame scope:** Bear Hunt and Gold Rush belong to later quests; Bank Robbery has new herb minigame content. Poker is available at all Towns and allows a limited wager from Party funds, with a chance to win or lose money; it does not feed the quest fund.
4. **Location/content authoring:** Snakeflats, Texas Freedom Ranch and the herb/brewery content will be authored before implementation.
5. **NPC art:** Texas Freedom, the Snakeflats Sheriff and the Bank Assistant art is authored (Texas Freedom and the Sheriff have full sets, the Bank Assistant an Idle sheet); only their `Data/Actors` files and animation-registry entries remain. The Law Keeper is Wyatt Garrett, so he reuses Wyatt's existing sprite and actor entry and gets no separate art.
6. **Ranch outcome:** Texas Freedom is a mini-boss fight. The objective is to survive 12 full rounds, using the existing `survive_rounds` win condition.
7. **Temporary herb Locations:** the generated herb-trail Locations disappear when the Trail is finished. They are never permanent Overworld map entries, and each new expedition reseeds instead of revisiting cleared Locations.
8. **Law Keeper identity:** the Law Keeper is Wyatt Garrett — the same character and sprite. The duplicate Law Keeper actor in `OutsideBank` and `AfterFight` is merged into Wyatt Garrett and the Law Keeper's lines become his.
9. **Wyatt Garrett's speaker label:** dialog shows `????` for Wyatt Garrett until his introduction line, then `Wyatt Garrett`. The actor is always Wyatt Garrett and the label is authored per shot; the Law Keeper label never reaches the screen.
10. **No herb-trail Journal marker:** the generated herb Locations are never marked on the Journal's Map tab. `raise_robbery_funds` has no map target, so `getCurrentMapMarkers()` publishes nothing for it (no quest badge, no "Show on map" navigation) and its Quests row has no map action, even though the Locations themselves exist out on the trail.
11. **Herb art:** Golden Alexander, Bee Balm, St John's Wort and Yarrow are authored — 12×12 world sprites in `Assets/Interactables/` and 24×24 variants in `Assets/Quests/`. Only item data, the herb minigame and the loot/fund wiring remain.
