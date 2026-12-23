# Bank Robbery Implementation Plan

**Status: active implementation plan (revised 2026-12-16). The core quest dependency model, B2 economy/Journal, B3 content runtime, B3.5a generated-Location foundation and B4 explosion/staging work are present. All B3.5c remediation gates are fixed: Continue, generated-source reachability/real traversal, complete harvest validation, expedition area stream lifecycle, held result acknowledgement and executed entrance/stable-return checks. B3.5b and B5's player-driven herb loop are accepted.** The runtime includes the cutscene trigger contract, repaired cutscenes/settings, saloon/Snakeflats/bank Locations, the ranch cutscene-to-Shootout hand-off, encounters, Trail Return screen, Overworld anchors/map targets and authored animation-registry entries. Expedition Continue resolves the descriptor's shared scene; generated herb chunks validate borders, arrivals and sources with deterministic retries and pass real player traversal; one command validates the exact Clean Cut result against the generated source before loot/depletion; dynamic entrance areas stream out, reconstruct once and rebuild on same-id descriptor changes; completed Clean Cut results remain readable until acknowledgement; returns do not auto-enter and entrances re-arm after the player leaves. **B4 is partially implemented:** the bank explosion is a layered particle effect and staged action animations are validated; the persistent Trail HUD and dedicated expedition entrance-marker art are now implemented, while horse art remains deferred. The Location player art is final: the played character is Walker Langley, so the `PlayerLocation` registry entry intentionally uses his authored Idle/Run sheets.

This document turns the Phase B review into an implementation contract for the first main quest, **Bank Robbery**. It covers the quest steps, parallel objectives, the separate quest fund, the Clearwater Grove expedition loop, dialogue-data repair and the missing content/assets. [Canonical quests](../../Quests.md) remains the story reference; this document is the implementation plan.

## Review answers first

### Can multiple steps be available at once?

**Yes in the domain, Map and Journal APIs.** `Globals/Quests.gd` stores completed objective ids and derives every available objective from the prerequisite graph. `completeObjective()` accepts any available objective, `getAvailableObjectives()` and `isObjectiveAvailable()` expose the full set, `getCurrentMapMarkers()` emits one marker per targeted available objective, and the Journal projects every available objective as its own Next row. The Quests tab consumes `current_objectives`, so a fork renders as two rows.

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
| Clearwater Grove expedition and Trail Return screen | Large | Temporary WFC-generated Locations that disappear when the Trail ends, deterministic visit/loot state, return UI and conversion |
| Generated-Location foundation and production Clearwater Grove expedition slice | Extra large, split into B3.5a/B3.5b | Deterministic sessions and safe resume/transitions are prerequisites; production anchors/lifecycle, persistent herbs and Clean Cut form the second playable slice |
| Reward/progression integration | Medium | One-time rewards, overflow, Off-Trail blocking and progression projection |
| Dialogue data repair | Medium | Every Bank Robbery actor needs canonical names, positions and speaker labels (`????` before the Wyatt Garrett reveal); prose actions need executable staging |
| Bank Robbery locations, cutscene settings, encounters and art | Large | Only Lazysprings exists; 12 cutscene settings, Snakeflats and the ranch are absent, and the authored NPC/herb art still needs actor data, registry entries and gameplay wiring plus action staging |
| Tests, lint and documentation | Medium | Focused flow, save/restart, reward, UI and asset-lint coverage |

**Recommendation:** treat this as a multi-commit Phase B, not one patch. Land the quest dependency model, fund and trail contract first; then wire the Bank Robbery content; then do the artwork pass. The content/art work should not block the runtime contract, but the quest must not be marked fully implemented until the content requirements below are satisfied.

## Proposed Bank Robbery definition

**Quest id:** `bank_robbery`
**Title:** Bank Robbery
**Sort order:** 1
**Entry:** Start after `pistoleros_regroup` is complete when the player enters Lazysprings from the Overworld. The Town's authored entry data owns a one-shot `Arrival to Lazysprings` beat, so any approach plays it before the Town loads; the authored approach trigger just outside the town remains as the visual/approach cue (see [Cutscene trigger contract](#cutscene-trigger-contract)).
**Completion:** End at the Lazysprings saloon after the Snakeflats escape. Do not start Jailbreak automatically.

| # | Objective id | Journal text | Prerequisites | Completion |
|---|---|---|---|---|
| 1 | `arrive_in_lazysprings` | Arrive in Lazysprings. | `pistoleros_regroup` completed | Play `ArrivalToLazysprings` |
| 2 | `plan_the_continental_robbery` | Meet the gang at the Lazysprings saloon. | `arrive_in_lazysprings` | Play `TalkAtSaloon` |
| 3 | `raise_robbery_funds` | Gather herbs on the trail and return them to Lazysprings. | `plan_the_continental_robbery` | Complete the Clearwater Grove expedition and confirm the Trail Return; quest fund reaches 200 |
| 4 | `get_horses_from_texas_freedom` | Get horses from Texas Freedom’s ranch. | `plan_the_continental_robbery` | `TexasFreedomRanch` → ranch Shootout survives 12 full rounds (objective owner) → `TexasFreedomFightEnd` → `TexasFreedomEscape` (narrative chain) |
| 5 | `prepare_for_snakeflats` | Meet the gang back in Lazysprings. | `raise_robbery_funds` **and** `get_horses_from_texas_freedom` | Play `BreweryAfterMoney` on entering Lazysprings after the confirmed Trail Return loot screen (no brewery Location) |
| 6 | `travel_to_snakeflats` | Travel to Snakeflats. | `prepare_for_snakeflats` | Play `ArrivalAtSnakeflats` |
| 7 | `rob_the_snakeflats_bank` | Rob the Snakeflats bank. | `travel_to_snakeflats` | Play `InTheBank` with the safe explosion and haul staged inside the cutscene; the 500 Party money reward lands through the completion command |
| 8 | `escape_snakeflats` | Fight your way out and escape with the money. | `rob_the_snakeflats_bank` | `OutsideBank` → Sheriff encounter victory → `AfterFight` → `WGLeavesWithGwyneth` |
| 9 | `return_to_lazysprings` | Return to the Lazysprings saloon. | `escape_snakeflats` | Play `AfterRobberySaloon`; complete the quest |

Objectives 3 and 4 are the parallel fork. Objective 5 is the join. The player may complete the herb fund first, the ranch first, or interleave them. The domain, Journal and Map APIs expose both while they are available, and the Quests tab renders one Next row per available objective. The exact placements and gates for every cutscene are defined in [Cutscene trigger contract](#cutscene-trigger-contract).

### Quest target map

| Objective | Target |
|---|---|
| `arrive_in_lazysprings` | Lazysprings |
| `plan_the_continental_robbery` | Lazysprings |
| `raise_robbery_funds` | Generated Clearwater Grove expedition (no Journal map marker — the Locations are expedition-scoped) |
| `get_horses_from_texas_freedom` | Texas Freedom Ranch |
| `prepare_for_snakeflats` | Lazysprings |
| `travel_to_snakeflats` | Snakeflats |
| `rob_the_snakeflats_bank` | Snakeflats |
| `escape_snakeflats` | Snakeflats |
| `return_to_lazysprings` | Lazysprings |

The map manifest now lists nine Locations, including Texas Freedom Ranch and Snakeflats with their regenerated anchors; the ranch entry marks its cutscene hand-off anchor rather than an enterable Location. The Clearwater Grove expedition's generated Locations are dynamic and temporary: they exist only while the expedition is active and **disappear when the Trail is finished**, so they never become permanent map manifest entries. Their authored anchors live in the three chunks surrounding Lazysprings (`8#16`, `8#18`, `9#17`), not in the town chunk. `raise_robbery_funds` carries no `map_target_id`, so `getCurrentMapMarkers()` emits nothing for it (no quest badge, no "Show on map" navigation) and the Quests tab shows no map action; while the expedition is active the Journal map instead draws temporary Clearwater Grove expedition markers from the saved descriptor anchors, which the player follows into the surrounding chunks. Do not put coordinates in quest data. The current definition authors targets for the non-herb objectives; production lint rejects any authored target that does not resolve.


## Runtime model changes

### Objective dependencies

Add `prerequisite_objective_ids: Array[String]` to `QuestObjectiveDefinition`. Existing prologue objectives receive the previous objective as their prerequisite, preserving current behavior. Bank Robbery uses the fork/join shown above.

Runtime state becomes:

- completed objective ids;
- available objective ids derived from definitions and completed ids;
- quest status;
- the separate quest-fund balance, owned by `Globals/QuestFund.gd` rather than the quest state.

Completion is now “an available, incomplete objective” rather than “the one current objective.” `completeCurrentObjective()` remains as a compatibility wrapper for callers that only have one available objective; new content uses `completeObjective(questId, objectiveId)`.

Derived queries:

- `getAvailableObjectiveIds(questId)`
- `isObjectiveAvailable(questId, objectiveId)`
- `getAvailableObjectives(questId)`
- `getCurrentObjectiveId()` remains a compatibility “first available” query
- `getCurrentMapMarkers()` emits every available objective with an authored target; an objective without one (the generated Clearwater Grove expedition) emits no marker, so `UI/Journal/Tabs/MapTab.gd` draws no quest badge for it (active expedition Locations draw their own temporary herb markers from `TrailExpedition` descriptors)
- `getCurrentObjectiveTarget()` uses deterministic authored order for Vamoose/checkpoint routing

Save validation must accept any subset of objectives that respects prerequisites. Unknown, duplicate and prerequisite-violating objectives are rejected. The quest state format version must bump; old linear prologue saves migrate to the same dependency shape.

### Quests tab

**Implemented (B2, 2026-12-06):** the Journal projection carries `current_objectives: Array[Dictionary]`. The Next section renders one row per available objective, in authored order, with its own map action per target. The Clearwater Grove expedition objective has no authored target, so its row shows no map action. The progress/history section stays completed-objective history. `fund_target` is projected from the quest definition and the balance is read from the fund provider.

The Quests tab also gains a **Quest fund** row for Bank Robbery (`Bank Robbery Fund: X / 200`). Completed objectives and objective history remain the sole progression display. Hidden/future objectives must not be exposed, and the tab remains read-only.

### Cutscene and trigger API

- Cutscene quest shots call `completeObjective()` and keep the existing replay-idempotency behavior.
- `QuestEncounterTrigger` uses `isObjectiveAvailable()`; the ranch and herb content can both be live while either branch is incomplete.
- The join objective is unavailable until both branch objectives are complete.
- No trigger may infer availability from a local flag or from `Party.money`.
- Placement, gating and hand-off of the twelve Bank Robbery cutscenes are specified in [Cutscene trigger contract](#cutscene-trigger-contract); sequential beats use `nextCutscene` rather than overlapping triggers, and after-fight beats are victory-gated.

## Economy: Party money, quest fund and rewards

### Starting money

`Party.money` starts at **25**, not 1000. This is the canonical first-pass New Game balance for this plan and must update the Party baseline and reset tests.

### Separate Bank Robbery fund

**Implemented as `Globals/QuestFund.gd` (autoload `QuestFund`); never store the fund in `Party.money`, the Poker table wallet, or an ad-hoc scene node.**

API:

- `getFund(questId) -> int`
- `addFromTrailLoot(questId, amount, sourceId) -> Dictionary` (Trail-gated)
- `spend(questId, amount) -> Dictionary`
- `exportState()` / `importState()` / `resetForNewGame()`

The fund is saved with the session (`fund` save domain) and reset by New Game. It is not carried inventory and cannot be spent through the vendor UI.

### Clearwater Grove loop

This is the Bank Robbery implementation of `raise_robbery_funds`:

1. From Lazysprings, the player uses the Trail departure while `raise_robbery_funds` is available.
2. A Trail expedition seeds a small set of Clearwater Grove expedition Locations in nearby Overworld chunks around Lazysprings. First pass: three Locations. They are expedition-scoped: they exist only while that Trail is active and disappear when it is finished.
3. Those Locations use the same WFC generation pipeline and Location construction pattern as Clearwater Grove (`LocationMap`, `LocationGeneration`, `WFCChunkGenerator`). **They share the existing `ClearwaterGroveInput1.tscn`, `ClearwaterGroveInput2.tscn` and `ClearwaterGroveInput3.tscn` input set and its WFC model; the inputs are not cloned.** All three Clearwater Grove expedition Locations use one shared `ClearwaterGroveExpedition` definition that extends Clearwater Grove's production configuration and generated layout; each Location keeps a unique internal runtime id (`ClearwaterGroveExpedition1..3`), generated session id and saved Overworld anchor, while the Journal displays every one as Clearwater Grove without numbering. Every generated chunk spawns all three trail herbs with rarity-driven counts (Bee Balm common 4–6, St. Johns Wort uncommon 2–4, Yarrow rare 1–2). All three Locations use 32×64 chunks and Clearwater Grove's generated 75-chunk layout; the former per-location aliases and smaller authored layouts were removed. They have no permanent manifest entry, quest badge or Quests-tab map action. While the expedition is active, `MapTab._refreshExpeditionMarkers()` draws temporary round-green markers from their descriptor anchors; this is separate from the generic manifest-Location diamond used by the static Clearwater Grove POI. The Overworld entrances use a separate `FloatingIcon` with `Assets/Icons/ClearwaterGroveIcon.png`; this does not change the generic static-POI or temporary expedition Journal glyphs.
4. The player chooses which Locations to enter and how much to explore. There is no forced order and no requirement to clear every seeded Location.
5. Herb content produces **quest-specific loot** through the **Clean Cut** herb-picking minigame and the result/commit contract in [Generated Location Polish](Generated%20Location%20Polish.md#13-herb-minigame-and-reward-contract). Four timing cuts produce 4–12 units; the minigame emits a result but never writes expedition, Party, score or fund state. Bear Hunt and Gold Rush are later-quest minigames and are not part of this fund.
6. The player returns to Lazysprings. A new **Trail Return** screen shows the expedition loot; the confirmed conversion feeds the Lazysprings-entry join trigger, which plays `BreweryAfterMoney` when the join objective is available.
7. Quest-specific loot is converted to Bank Robbery fund currency. Normal loot remains Party loot. The conversion is applied only when the player confirms the return screen.
   - First-pass conversion: one herb/quest-loot unit = one fund unit.
   - Quest loot carries its `quest_id`; Trail Return routes tagged loot to that quest fund and everything else to Party.
8. If the fund is still below 200, the player can leave on another expedition. The previous expedition's Locations disappeared with its finished Trail, so each new expedition seeds a fresh set of three Locations from the deterministic next seed; visited/cleared state never carries over between expeditions.
9. `raise_robbery_funds` completes after the confirmed Trail Return when the fund reaches 200. Further Bank Robbery quest-specific loot continues to the quest fund unless a later cap is authored.

**Production status (2026-12-14):** B3.5a is implemented. B3.5b's three shared-input Clearwater Grove expedition Locations, departure seeding, dynamic areas, persistent herbs and Clean Cut are present and accepted. B3.5c-1 resolves Continue through the descriptor's shared scene; B3.5c-2 validates required borders, safe arrivals and herb sources with deterministic retries and real player traversal; B3.5c-3 validates the complete Clean Cut result against the generated source in one atomic loot/depletion command; B3.5c-4 streams dynamic areas out and back, reconstructs each exactly once and rebuilds same-id descriptor changes; B3.5c-5 holds accepted/refused results until explicit acknowledgement and blocks Journal/transition access meanwhile; B3.5c-6 executes the real-body entrance probe and stable-return gate. See [Generated Location Polish](Generated%20Location%20Polish.md). The old `HerbGathering` payout prototype is retired and the Lazysprings saloon building door remains the production entrance.

The active expedition's seed, generated Location descriptors (runtime id, generation definition, Overworld chunk/tile anchor and session), visited/cleared state and pending Trail Return loot must be saved. Static generated sessions belong to `GeneratedLocations`; expedition sessions belong only to `TrailExpedition`. A restart must not reroll the same expedition or duplicate its payout. Ending the Trail finishes the expedition: its generated Locations are removed from the world, their recorded descriptors, sessions and cleared state are discarded, and the next expedition reseeds from the next deterministic seed. The Trail Return screen must apply its result exactly once and must not be reopenable as a second payout. Trigger it on Lazysprings return while this quest expedition has pending loot; do not show it for unrelated Towns or ordinary Trails.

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

The Bank Robbery cutscene scripts originally lacked executable staging. They now carry executable `animation`, `move` and `particles` shots for the required action beats; the historical repair notes below document the intended staging rather than pending runtime work.

### Actor names and positions

- Normalize every actor name to its canonical full name:
  - `Gwyneth` → `Gwyneth Remington`
  - `Walker` → `Walker Langley`
  - `Morrison` → `Morrison Branson`
  - `Manuel` → `Manuel Cárdenas`
- The **Law Keeper is Wyatt Garrett** — the same character, actor data and sprite. Merge the duplicate `Law Keeper` and `Wyatt Garrett` actor entries in `OutsideBank` and `AfterFight` into one `Wyatt Garrett` actor and give the Law Keeper's lines to Wyatt Garrett; nothing in data or art may declare a separate Law Keeper character.
- Add an explicit `position` for every actor in every Bank Robbery cutscene. The cutscene loader assigns `actorData.position`; missing values are not valid content.
- Keep `type` consistent with the animation registry. Snakeflats Sheriff and Bank Assistant are resolved: the Sheriff has authored actor/registry data, and the Bank Assistant has an explicit cutscene-only registry entry. The Law Keeper is resolved as Wyatt Garrett.

### Speaker labels and the Wyatt Garrett reveal

Dialog shots now support an optional `speaker` label, defaulting to the actor's canonical name and shown above the text (`UI/Dialog/Dialog.gd::setDialog(text, speaker)`).

Wyatt Garrett is the Law Keeper in disguise, so his **pre-reveal** lines display `????` while the actor stays `Wyatt Garrett` — same actor entry and sprite, so staging, animation and the cutscene actor list are unchanged:

- `OutsideBank`: every Wyatt dialog line is labelled `????` (his only line there is "...Hmmm...").
- `AfterFight`: lines stay `????` until the introduction line ("And you wouldn't be far from the truth. I'm Wyatt Garrett, the Deputy Marshal of the Midwest Law."); from that line on the label is `Wyatt Garrett`.
- The `Law Keeper` label never reaches the screen, and no cutscene declares a separate Law Keeper actor.

The label is presentation only and must be authored per shot; it never changes the actor name used for lookups, staging or animation selection, and it must not be derived at runtime from cutscene order or a quest flag.

### Convert prose actions into staged shots

`Cutscene.advanceScene()` originally treated `"action"` as a no-op. The prose descriptions have been converted to executable `move`, `animation` and `particles` shots. Examples:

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

**Previously unwired art (resolved):** these sheets were once missing `Data/Actors` files or animation-registry entries. They now resolve through the registry entries listed below.

- **Texas Freedom** — `Assets/Characters/Named People/Texas Freedom/`: Idle, Idle Rifle, Draw Rifle, Run, Walk, Push Hat and Tip.
- **Snakeflats Sheriff** — `Assets/Characters/Unnamed People/Snakeflats Sheriff/`: Idle Revolver, Draw Revolver, Run and Walk.
- **Bank Assistant** — `Assets/Characters/Unnamed People/Bank Assistant/`: Idle only.

**Authored character assets (wired):**

- **Texas Freedom** — art plus `Data/Actors/Named People/TexasFreedom.gd` and its `TexasFreedom` registry entry (cutscenes animate through the registry only).
- **Snakeflats Sheriff** — art plus `Data/Actors/Named People/SnakeflatsSheriff.gd` and its registry entry.
- **Bank Assistant** — Idle art plus its cutscene-only registry entry; it needs no combat actor data, and its sheet must grow if more states are staged.
- **Player Location actor** — intentionally uses Walker Langley's authored Idle/Run sheets through the `PlayerLocation` registry entry: Walker is the played character, so this is the final Location art, not placeholder debt.

**Authored scripted animation/effects:** the Bank Robbery cutscenes carry `animation`, `move` and `particles` shots. The bank safe explosion is the B4 particle effect (`Nodes/Effects/ExplosionEffect`), and every staged action animation resolves to an authored registry state.

**Authored props and herb art:** the bank safe is `Assets/Indoor Objects/Safe.png`, and the herb interactables are authored in `Assets/Interactables/`: `GoldenAlexander.png` (12×12, with `GoldenAlexanderShake`/`GoldenAlexanderSway` already referenced by `Animations/Locations/Flowers/GoldenAlexanderAnimations.tscn`), `BeeBalm.png`, `StJohnsWort.png` and `Yarrow.png` (all 12×12), plus 24×24 versions of the three herbs under `Assets/Quests/`. `Assets/Tools/Dynamite.png` exists. The herb art is wired into the B3.5b Clearwater Grove expedition and Clean Cut; the explosion is the B4 particle effect, so no explosion art is required. Horse art remains deferred and brewery prop art is not required.

### Cutscene setting scenes

The 12 stages live under `res://Location/Locations/Bank Robbery/<canonical name>/<PascalCase>.tscn`. The trigger name, the setting folder, the scene file and the data file all derive from one **canonical name** (Godot's `String.capitalize()` with spaces removed), so a beat's name must satisfy that derivation — for example "W G Leaves With Gwyneth" yields `WGLeavesWithGwyneth`.

| # | Canonical name (trigger, folder, data file) | Trigger |
|---|---|---|
| 1 | `Arrival to Lazysprings` | Overworld chunk `#8#17` arrival trigger |
| 2 | `Talk at Saloon` | Saloon building door entry |
| 3 | `Texas Freedom Ranch` | Overworld ranch anchor (no enterable Location) |
| 4 | `Texas Freedom Fight End` | Ranch anchor, on Shootout return |
| 5 | `Texas Freedom Escape` | chained from 4 |
| 6 | `Brewery After Money` | Lazysprings entry after the Trail Return (no brewery Location) |
| 7 | `Arrival at Snakeflats` | Snakeflats entry |
| 8 | `In the Bank` | Bank interior entry |
| 9 | `Outside Bank` | chained from 8 |
| 10 | `After Fight` | Snakeflats encounter marker, on Shootout return |
| 11 | `W G Leaves With Gwyneth` | chained from 10 |
| 12 | `After Robbery Saloon` | Saloon building door entry after the escape |

Each stage contains a blockout floor, a `Fade` (the loader requires `Fade/CanvasLayer/ColorRect`), the Bank Robbery arc on its root, and — for `In the Bank` — the safe sprite and the `SafeExplosion` particle node the action shot targets. Placeholder blockout art is intentional; the art pass is B4.

### Gameplay Locations

- **Lazysprings** exists. The Bank Robbery join trigger is at the player spawn. Saloon access is repaired: the placeholder General Store vendor door at `(294, 266)` is now the `SceneDoor` to `Lazysprings Saloon`, and the temporary `Entities/SaloonEntrance` at `(150, 43)` is removed. There is exactly one saloon entrance, at the saloon building; the other vendor doors and bank interior are unchanged.
- **Lazysprings Saloon** is authored as a pre-generated interior; it hosts `Talk at Saloon` and the objective-gated `After Robbery Saloon`, and its street door returns to the Town.
- **Texas Freedom Ranch** is a cutscene hand-off, not a Location: the Overworld anchor (chunk `#8#16`) plays the confrontation cutscene, that beat's `nextEncounter` launches the 12-round `TexasFreedomStandoff`, and the same anchor's `Ranch After Fight` trigger plays the victory-gated after-fight beat when the Shootout returns the party to the tile. There is no enterable ranch Location, yard trigger or encounter marker.
- **Snakeflats** is authored as a pre-generated Location (chunk `#9#17`) with the arrival beat, a bank door, the Sheriff ambush marker, the victory-gated after-fight beat and a trail exit.
- **Snakeflats Bank** is authored as a pre-generated interior hosting `In the Bank`, with the safe prop and a street door.
- The Overworld manifest lists nine Locations (the previous seven plus Texas Freedom Ranch and Snakeflats); the regenerated PNG/manifest include their entrance props and map anchors.
- New static Location ids need chunk scripts, map manifest regeneration, `pregenerated`/`isTown` flags and resume/vendor ownership decisions; both new Locations are non-town, so the Snakeflats bank reward stays On Trail as the contract requires.
- The Clearwater Grove expedition's WFC Locations are expedition-scoped and temporary: they exist only while their Trail is active and disappear when it is finished. Only the active expedition's descriptors, sessions, deterministic Overworld anchors and cleared state need a save contract, independent of the static map manifest; nothing about them is added to `OverworldMapData.tres`. **This production authoring is implemented and accepted as B3.5b on the B3.5a generated-session foundation.**



## Cutscene trigger contract

This is the authoritative placement/gate/hand-off contract for the 12 Bank Robbery cutscenes. It supersedes any earlier assumption that beats fire from arbitrary interaction points or from overlapping trigger areas.

### Firing rules every trigger follows

- A **cutscene trigger** is a `Nodes/Cutscene/Cutscene.tscn` `Area2D` under `Cutscenes/<cutscene name>/Cutscene`; its `body_entered` calls `playCutscene()` on the Location root (`Nodes/Cutscene/Cutscene.gd`). It fires automatically on overlap, with no INTERACT step.
- **Encounter triggers are separate.** `Location/Entities/Quest/QuestEncounterTrigger.gd` is proximity + INTERACT, so a fight is never started by walking through its marker.
- The gate is `Cutscene.canPlayCutscene()` (`Globals/Cutscene.gd`): unplayed **and** the cutscene's first `complete_objective` objective is currently available. Bank Robbery completion shots are now authored, so these availability gates participate in the implemented quest flow.
- A played flag commits once, after the terminating shot (`Cutscenes/Cutscene.gd::_commitNarrative()`); `BaseLocation.initLocation()` disables already-played areas. Replays are inert and a failed gameplay shot leaves the trigger armed.
- A Shootout return restores the **launch** scene at the **exact launch player position** (`SceneManager._restoreShootoutOrigin()`). An after-fight trigger placed on the encounter marker therefore fires on return, and must be gated on victory, not on the objective still being available.
- **"After previous cutscene" is sequential data, not a second trigger.** Beats 5, 9 and 11 have no `Area2D` trigger at all: they play through `nextCutscene` chaining (below), so there is no overlap chain to place, no duplicate body-entered race and no player control between linked beats.

### Required runtime additions

1. **Arc selection per Location.** `BaseLocation.playCutscene()` sets `Cutscene.cutsceneName` but never `cutsceneArc`, and only New Game sets `"Pistoleros Regroup"`. Every Bank Robbery Location carries an authored arc (`cutsceneArc = "Bank Robbery"`) applied before `canPlayCutscene()`, so gating, data loading and the setting path all resolve under `Location/Locations/Bank Robbery/`.
2. **`nextLocation` gains a scene key.** Supported destinations: the current arc `location` behavior; `{ "sceneKey": "pregenerated_location", "location": "Lazysprings", "playerPosition": ... }` for town hand-offs; `{ "overworld": true, "chunk": ..., "tile": ... }` for Overworld exits. The interpreter currently always calls `changeScene("location")` with `cutscene.nextLocation`, which cannot reach a Town or the Overworld.
3. **`nextCutscene` for sequential beats.** Cutscene data may declare `nextCutscene = { "arc": "Bank Robbery", "name": "<next name>" }`. On the terminating shot the interpreter commits the current cutscene, then loads the named cutscene's data and setting and plays it in the same cutscene scene instead of landing in a Location. Only the last cutscene of a chain lands through `nextLocation`. Chains are `TexasFreedomFightEnd` → `TexasFreedomEscape`, `InTheBank` → `OutsideBank` and `AfterFight` → `WGLeavesWithGwyneth`.
4. **An Overworld arrival trigger.** Nothing in `Overworld` can start a cutscene today (`OverworldEvents` outcomes are only `none`/`encounter`). The chunk script gains an authored `triggers` entry (tiles + cutscene name + gate) and `Overworld` creates an `Area2D` for it, mirroring `createLocation()`.
5. **Town cutscene support or interiors.** `Lazysprings` is a `PregeneratedLocation` with no `Fade`/`Cutscenes`, and `SceneManager._applyContext()` only calls `initScene()`, so it cannot play cutscenes as-is. Saloon and town-entry beats therefore live in `BaseLocation` interiors that double as the cutscene settings; a beat that must fire inside the town scene itself requires the town root to gain `playCutscene()`, `Fade` and played-area disarming.
6. **Authored trigger gates.** Besides the availability gate, triggers may declare `requiresQuestCompleted` (quest entry), `requiresCutscene` (follow-up beats) and `requiresObjectiveCompleted` (victory-gated after-fight beats). Without these, an after-fight beat would also fire on defeat or flee, because its objective would still be available.
7. **Triggers that fire during a scene transition.** The saloon, bank and entry triggers sit at the player spawn, so they overlap the player while the Location is still fading in. `HelperFunctions.changeSceneWhenReady()` queues a cutscene request until the active transition finishes (the request must not be dropped), keeps it pending through its own load (a second trigger in the same window must not reload the incoming cutscene) and refuses to reload the scene already current. Cutscene hand-offs use the same route, so a quickly finished cutscene still lands in its Location.
8. **Entry beats (implemented).** A Location entry that starts a beat now routes to the cutscene before the Location exists: `SceneDoor.entryBeats` carries the saloon/bank beats, `locations` entries carry `entryBeats` for the Lazysprings join and the ranch/Snakeflats entries, and `Cutscene.playEntryBeat()` picks the first live beat (same gate keys as `canTrigger()`), then the cutscene's `nextLocation` lands the player. The confirmed Trail Return forwards the return Town's beats, so the join beat precedes the town load. The in-Location `Area2D` triggers remain as fallbacks for direct scene runs and disarm once the beat is played.

### The 12 triggers

| # | Cutscene | Trigger scene and moment | Gate | Hand-off |
|---|---|---|---|---|
| 1 | `ArrivalToLazysprings` | Overworld chunk `#8#17`, arrival `Area2D` a few tiles before the Lazysprings entrance tile `(22,38)`; fires when the player walks into the approach | `pistoleros_regroup` complete **and** `bank_robbery` unknown | Lazysprings town (`pregenerated_location`), entrance position |
| 2 | `TalkAtSaloon` | Lazysprings saloon interior (BaseLocation), trigger at the door entry tile; fires when the player walks in through the saloon door | `plan_the_continental_robbery` available | Same interior, a step past the trigger |
| 3 | `TexasFreedomRanch` | Overworld ranch anchor, chunk `#8#16` `locations` entry's `entryBeats`; fires when the party walks onto the anchor | `get_horses_from_texas_freedom` available | `nextEncounter`: the `TexasFreedomStandoff` Shootout, origin Overworld |
| 4 | `TexasFreedomFightEnd` | Same anchor, chunk `#8#16` `triggers` entry on the anchor tile; fires on returning from the Shootout because the player respawns at the launch position | 3 played **and** `get_horses_from_texas_freedom` **completed** (Shootout victory) | `nextCutscene: TexasFreedomEscape` |
| 5 | `TexasFreedomEscape` | **No trigger** — played as `nextCutscene` of `TexasFreedomFightEnd` | 4 played (implied by the chain) | Overworld (leave the ranch) |
| 6 | `BreweryAfterMoney` | **On entering Lazysprings**, immediately after the confirmed Trail Return loot screen. No brewery Location or interaction exists; the trigger is the Lazysprings entry point, not a brewery door | `prepare_for_snakeflats` available — the domain already requires fund 200 after the confirmed Trail Return **and** `get_horses_from_texas_freedom` completed | Lazysprings town center |
| 7 | `ArrivalAtSnakeflats` | Snakeflats entry Location, trigger at the spawn/approach tile; fires on entering Snakeflats | `travel_to_snakeflats` available | Snakeflats, past the trigger |
| 8 | `InTheBank` | Snakeflats bank interior, trigger at the entrance tile; fires on entering the bank | `rob_the_snakeflats_bank` available | `nextCutscene: OutsideBank` |
| 9 | `OutsideBank` | **No trigger** — played as `nextCutscene` of `InTheBank` | 8 played | Outside the bank, before the street; the player then walks to the Sheriff marker |
| 10 | `AfterFight` | Snakeflats street, trigger **on the Sheriff encounter marker**; fires on returning from the Sheriff Shootout | `escape_snakeflats` **completed** (Sheriff victory) | `nextCutscene: WGLeavesWithGwyneth` |
| 11 | `WGLeavesWithGwyneth` | **No trigger** — played as `nextCutscene` of `AfterFight` | 10 played | Overworld (leave Snakeflats) |
| 12 | `AfterRobberySaloon` | Lazysprings saloon interior, trigger at the door entry tile; fires when the player re-enters the saloon after the escape | `return_to_lazysprings` available (`escape_snakeflats` completed) | Lazysprings town; the quest completes |

Entering Lazysprings with a full fund but an unfinished ranch plays nothing at step 6; the trigger fires on the next Lazysprings entry after the ranch is complete, because `prepare_for_snakeflats` only becomes available once both branches are done. Nothing about that check reads a local flag or `Party.money`.

### Completion ownership

One owner per objective, so `canPlayCutscene()` and the Shootout result never complete the same objective twice.

| Objective | Completed by | Consequence for the cutscenes |
|---|---|---|
| `arrive_in_lazysprings` | Cutscene 1 (`start` + `complete_objective`) | Completion shot in data |
| `plan_the_continental_robbery` | Cutscene 2 | Completion shot |
| `raise_robbery_funds` | Trail Return confirmation (B3.6) | No cutscene |
| `get_horses_from_texas_freedom` | Ranch Shootout victory (`survive_rounds: 12`) | Beats 4 and 5 are narrative only |
| `prepare_for_snakeflats` | Cutscene 6 | Completion shot |
| `travel_to_snakeflats` | Cutscene 7 | Completion shot |
| `rob_the_snakeflats_bank` | Cutscene 8 (safe explosion and haul staged inside the cutscene) | Completion shot; the 500 Party money reward lands On Trail through the same command |
| `escape_snakeflats` | Sheriff Shootout victory | Beats 9, 10 and 11 are narrative only |
| `return_to_lazysprings` | Cutscene 12 | Completion shot; the quest completes |

### Failure, retry and persistence

- **Fight lost, fled or Vamoose:** the encounter re-arms on the reloaded scene; after-fight beats 4 and 10 stay inert because their victory gate fails, and nothing is marked played.
- **Leaving mid-chain:** unplayed beats stay armed; returning disarms only played areas, so the chain resumes at the first unplayed beat.
- **Save/restart:** played flags persist through the cutscene domain snapshot, so the gates survive a restart with no new save state.
- **Duplicate delivery:** the played flag commits once per terminating shot, and an already-played or objective-unavailable trigger is a no-op, so overlapping triggers cannot double-complete an objective or double-pay.
- **B3 ownership:** B3.3/B3.4 author the trigger scenes; B3.8 owns the Overworld arrival trigger, arc/`nextLocation`/`nextCutscene` plumbing, trigger gates and town/interior support; B3.9 owns the completion shots (beats 1, 2, 6, 7, 8, 12) and the Shootout-owned objectives.

### Manual-play findings (2026-12-12)

Observed in production play; objective ownership and save state are correct, so these are presentation/hand-off decisions rather than state defects.

- **Entry beats play before their Location loads.** Beats 2, 3, 6, 7, 8 and 12 are authored as entry beats on the gateway — the saloon and bank `SceneDoor.entryBeats`, and the Lazysprings/ranch/Snakeflats chunk `locations` entries — and `Cutscene.playEntryBeat()` routes to the cutscene before the Location exists; the cutscene's `nextLocation` then lands the player. The Trail Return confirmation forwards the return Town's entry beats, so the join beat also precedes the town load. The in-Location `Area2D` triggers remain as fallbacks for direct scene runs and disarm once the beat is played.
- **The ranch hand-off (implemented 2026-12-16).** `TexasFreedomRanch` authors `nextEncounter` and `Cutscene._leaveToEncounter()` hands straight off to the `TexasFreedomStandoff` Shootout with the Overworld as the return origin, so the interpreter needs no Shootout shot. The enterable Location, its yard trigger and the icon-only `Ranch Showdown` marker are gone: the chunk `#8#16` `locations` entry gates on `get_horses_from_texas_freedom` availability, plays the confrontation beat and arms the authored encounter when the beat is already played (the retry path after a loss), and the `Ranch After Fight` trigger plays the victory-gated after-fight chain on the return tile.


## Implementation sequence

### B1 — Core quest model

**Status: ✅ implemented (2026-12-05).** `QuestObjectiveDefinition.prerequisite_objective_ids`, DAG validation (unknown/self/repeated prerequisites, a required entry objective, cycles) and `prerequisitesMet()`/`availableObjectiveIds()` are in place; `Globals/Quests.gd` derives the available set, completes any available objective through `completeObjective()` (keeping `completeCurrentObjective()` as the first-available compatibility wrapper), publishes one marker per targeted available objective and stores only completed ids. The snapshot is format version 2 with version-1 linear migration. The prologue chain is explicit, `Data/Quests/Definitions/BankRobbery.tres` authors the nine objectives with the fork/join prerequisites, cutscene shots/cutscene gating/the encounter trigger/SceneManager use the new API, and `Tests/TestQuests` covers DAG validation, fork/join availability in both orders, out-of-order rejection, idempotency, active mid-fork restore, compatibility behavior and migration. The authored definition's non-herb objectives now resolve their ranch, Snakeflats and Town targets through the manifest; only the expedition-scoped herb objective stays without an authored target.

1. ✅ Add prerequisite ids to objective definitions and the Bank Robbery definition.
2. ✅ Refactor `Quests` to derive available objectives and complete any available objective.
3. ✅ Preserve the linear prologue through explicit prerequisites.
4. ✅ Bump the quest save format and validate prerequisite-respecting state.
5. ✅ Update cutscene and quest-encounter callers.
6. ✅ Update map-marker and objective-query APIs.
7. ✅ Add `TestQuests` coverage for fork/join availability, out-of-order rejection, idempotency and save migration.

#### B1 documentation, comments, and test alignment plan

Scope this maintenance pass to the implemented B1 dependency model and its directly related docs/tests. (History: that pass predates B2, which has since replaced the first-available Journal projection with multi-row Next rendering.) The runtime exposes every available objective to domain queries and Map markers, while the Journal projection and Quests tab intentionally still show only the first available objective until B2. Do not implement B2–B4 features or fix unrelated vendor-content failures in this pass.

1. **Documentation:** update `Docs/Quests.md`, `Journal/Quests.md`, `Content and Balance Catalog.md`, `System Coherence.md`, `Implementation Gaps.md`, `Next Steps Implementation Plan.md`, and `Testing.md`. Describe the data-only Bank Robbery definition, prerequisite DAG, primary completion/availability APIs, version-2 persistence, and first-available Journal projection accurately. Keep historical implementation stages labeled as history rather than presenting their old state as current.
2. **Comments:** in touched source and test files, explain durable behavior and non-obvious invariants. Move phase/commit chronology out of code comments and retain parameter structure notes for untyped collection parameters.
3. **Tests:** use `completeObjective()` and `isObjectiveAvailable()` for primary-path coverage in `TestQuests`, `TestQuestTriggers`, `TestEncounterFlow`, `TestOverworldMapTab`, `TestSaveGame` and `TestSaveRestart`; keep focused checks for the first-available compatibility APIs; cover active mid-fork save/restore and inconsistent active/completed snapshot statuses without changing production behavior.
4. **Validation:** run only `TestQuests`, `TestQuestTriggers`, `TestEncounterFlow`, `TestOverworldMapTab`, `TestSaveGame`, `TestSaveRestart`, and `TestContentLint`. Record the observed results in `Testing.md`; do not claim a full-suite run or unrelated fixes.

**Outcome: completed (2026-12-05).** The scoped documentation, durable comments and focused tests are aligned. All seven planned suites pass; see `Testing.md` for the exact validation record. This maintenance pass changed no production behavior.

### B2 — Economy, fund and Journal

**Status: ✅ implemented (2026-12-06).**

1. ✅ `Party.money` starts at 25; the New Game reset restores the same canonical baseline.
2. ✅ `Globals/QuestFund.gd` (autoload `QuestFund`) owns `getFund`, `addFromTrailLoot`, `spend`, `exportState`/`importState`/`resetForNewGame`. It is a save domain (`fund`, snapshot format 1) and resets with New Game.
3. ✅ `Globals/TrailExpedition.gd` (autoload `TrailExpedition`) owns the active expedition (quest id, return Town, seed, generated Location ids, visited/cleared flags and pending loot). It binds `Locations.trailStateChanged`, so ending the Trail discards the expedition, and it is a save domain (`expedition`, snapshot format 1) audited against `locations.onTrail`.
4. ✅ `confirmTrailReturn({ townId })` converts quest-tagged loot to the fund (1 unit = 1 fund unit) and untagged loot to Party money exactly once, only while the Trail reward gate is open, and rolls the fund back when the Party grant is refused.
5. ✅ Clean Cut (`Minigames/Herb Picking/HerbPicking.*`) replaced the `HerbGathering` payout prototype. It owns seeded timing, four bounded cuts and one result, never writes money/points/fund, and leaves the persistent source and quest loot to `TrailExpedition.commitHerbHarvest()`. Cancellation or a refused result consumes nothing.
6. ✅ `rob_the_snakeflats_bank` authors `reward_money = 500`; `Quests.completeObjective()` grants it once and refuses the completion when the Trail gate (or the Party service) rejects it. No other objective carries a reward.
7. ✅ The Quests tab renders one Next row per available objective with per-row map actions, plus a `Bank Robbery Fund: X / 200` row for an active quest with an authored `fund_target`.
8. ✅ `Tests/TestTrailExpedition.tscn` covers Off-Trail blocking, the exactly-once Trail Return conversion, a rejected Party grant rollback, duplicate completion, the 500 reward and New Game reset; `TestSaveGame` covers fund/expedition persistence (save format 5 with a version-4 migration) and `TestQuests`/`TestQuestsTab` cover the projection, multi-row rendering and fund row.

Capacity overflow is not reachable in Bank Robbery because every authored reward and Trail Return payload there is money. Generic item/resource/legendary quest rewards now build prepared items and flow through `Party.grantRewards()` (Phase B item 8), which pre-checks capacity and commits items plus money all-or-nothing; `TestQuestRewards` covers full/partial inventory refusal and retry.

### B3 — Bank Robbery content

**Status (2026-12-14):** items 1–11 have code. Item 5's B3.5a/B3.5b foundation and all B3.5c remediation gates are implemented and accepted through [Generated Location Polish](Generated%20Location%20Polish.md).

1. ✅ Canonical actor names/positions and `????` speaker labels are authored across the 12 scripts; the Law Keeper is merged into Wyatt Garrett.
2. ✅ Prose actions became `animation`/`move`/`particles` shots (safe explosion, lawgivers walking in, Gwyneth's draw, Wyatt's draw/hat beat, the grab, Walker walking out).
3. ✅ The 12 setting scenes exist under `Location/Locations/Bank Robbery/<canonical name>/` with `Fade`, the Bank Robbery arc and the bank's safe/explosion nodes; art is a deliberate blockout until B4.
4. ✅ `Lazysprings Saloon`, `Snakeflats` and `Snakeflats Bank` are authored as pre-generated Locations with their doors, triggers and the Sheriff encounter marker; the ranch is a cutscene hand-off with no enterable Location (item 12). Lazysprings gained the join trigger and temporary saloon access. The production saloon entrance is repaired in item 11.
5. ✅ **Implemented and accepted:**
   - **B3.5a — generated-Location foundation:** implement Generated Location Polish Phases 0–1. Characterize the current 24×48 pipeline; add deterministic generated sessions/local RNG, static session persistence and safe generated resume; defer initialization until context application and gate checkpoints on readiness; implement transition locking, safe arrival, camera limits and explicit Overworld exits; remove debug actor/navigation content. Static and expedition session ownership stay disjoint.
   - **B3.5b — production Clearwater Grove expedition slice:** one shared `ClearwaterGroveExpedition` definition extends Clearwater Grove's production configuration, generated layout, input scenes/WFC model and one scene for all three Clearwater Grove expedition Locations, with saved descriptors/sessions, departure anchors, persistent plants, rarity-driven herb spawning and Clean Cut. B3.5c-1..6 resolved expedition Continue, generated-source reachability, complete harvest validation, the dynamic-area stream lifecycle, held result acknowledgement and entrance/stable-return coverage. Ordinary herb resources remain Phase D.
   - **B3.5c — review remediation (B3.5c-1..6 fixed):** descriptor-based Continue, required-border/safe-arrival/herb reachability, one validated atomic harvest command, stream-out/stream-in reconciliation, player-acknowledged results and executed entrance/return probes are complete. [Generated Location Polish](Generated%20Location%20Polish.md) records the completed exit gates.
6. ✅ The Trail Return screen (`UI/Trail Return/`) opens when entering the expedition's return Town while loot is pending, and applies the conversion exactly once.
7. ✅ `TexasFreedomStandoff` (survive 12 rounds) and `SnakeflatsSheriffAmbush` (rout) are authored; both are quest encounters with no combat loot, and the ranch/Sheriff Shootouts own their objective completions.
8. ✅ The Overworld arrival trigger, the Lazysprings join trigger and the sequential/victory/entry gates are authored per the trigger contract.
9. ✅ Quest shots are authored with the completion ownership in that contract (beats 1, 2, 6, 7, 8, 12 complete; the ranch and Sheriff objectives complete through their Shootouts).
10. ✅ The Overworld chunks carry the new anchors and entrance props, the map manifest/PNG are regenerated, and `Texas Freedom Ranch`/`Snakeflats` map targets are wired.
11. ✅ **Lazysprings saloon entrance:** the placeholder vendor door at `(294, 266)` is replaced by the `SceneDoor` to `Lazysprings Saloon` (`targetPosition = Vector2i(320, 330)`), and the temporary `Entities/SaloonEntrance` at `(150, 43)` is removed. The town has exactly one saloon entrance, at the saloon building, and no saloon interaction routes to the General Store vendor. `TestBankRobberyContent` asserts the rebuilt door and the absent placeholder.
12. ✅ **Ranch hand-off (implemented 2026-12-16):** the enterable `Texas Freedom Ranch` Location and its icon-only showdown marker are removed; `TexasFreedomRanch` authors `nextEncounter` and hands straight off to the `TexasFreedomStandoff` Shootout with the Overworld as the return origin. The chunk `#8#16` `locations` entry plays the confrontation beat and arms the authored encounter, a `Ranch After Fight` `triggers` entry plays the victory-gated after-fight chain on the return tile, and `TestBankRobberyContent`/`TestBankRobberyFlow` cover the hand-off.

### B4 — Art/content pass

**Status (2026-12-10): partially implemented.** The explosion is now a layered particle effect; horse art is deliberately deferred. Actor art was already wired and is now guarded by tests.

**Prerequisite/status:** the B4 art work landed independently. B3.5a is implemented; B3.5b/B5 production Clearwater Grove expedition acceptance is restored on the completed [Generated Location Polish](Generated%20Location%20Polish.md) gates.

1. ✅ **Actor art wired:** `Data/Actors/Named People/TexasFreedom.gd`, `Data/Actors/Named People/SnakeflatsSheriff.gd` and the `TexasFreedom`/`SnakeflatsSheriff`/`BankAssistant` animation-registry entries use the authored sheets; the Bank Assistant is cutscene-only and needs no combat data file. The Law Keeper needs no art: he is Wyatt Garrett and uses Wyatt's existing sprite. `TestContentLint` validates every registry sheet, and `TestBankRobberyContent` asserts every cutscene actor resolves through the registry.
2. ✅ **Explosion/staging effects (particles):** `Nodes/Effects/ExplosionEffect.gd` builds five one-shot `CPUParticles2D` layers (flash, fireball, sparks, debris, smoke) with generated textures/ramps, additive blending for the hot layers and a `finished` signal for blocking shots. The `In the Bank` setting instances it as `SafeExplosion`, and the cutscene's particle shot fires it. Herb art and the bank safe remain as authored; no brewery prop art is required.
3. ✅ **Cutscene blocking/action animations:** `OutsideBank`'s Deputy entrance now plays his authored `Idle Rifle` state during the blocking move (the Deputy has no walk sheet), and `TestBankRobberyContent` validates that every staged action animation resolves to an authored registry state so a missing state cannot silently freeze an actor.
4. ✅ **Player Location art is final:** the played character is Walker Langley, so `PlayerLocation` intentionally uses his authored Idle/Run sheets; there is no placeholder debt to resolve.
5. ⏳ **Deferred visual-art scope:** horse art remains deferred, and the cutscene setting floors intentionally remain blockout art until a later visual pass. This is the remaining B4 art scope; it does not block the implemented quest flow or the completed B3.5c Clearwater Grove expedition gates.
6. ✅ **Trail HUD and dedicated entrance art:** `UI/Trail Status/TrailStatusIndicator.*` uses `Assets/Icons/OnTrailIcon.png` in SceneManager layer 4, visible only while On Trail and refreshed from the Locations signal. Expedition entrances now use `Assets/Icons/ClearwaterGroveIcon.png`; the Journal's temporary expedition glyph remains separate. `TestTrailStatus.tscn` covers HUD transitions and `TestExpeditionLocations` asserts the new entrance texture.

### B5 — Tests and documentation

**Status: accepted (2026-12-14).** Every bullet below is covered by a focused suite; the whole quest is additionally driven end to end by `TestBankRobberyFlow`.

- ✅ Quest definition/order/prerequisite tests (`TestQuests`).
- ✅ Parallel completion in both orders and join gating (`TestQuests`).
- ✅ Quest fund only from the Bank Robbery Clearwater Grove expedition/minigame; normal loot to Party; Off-Trail blocking (`TestTrailExpedition`).
- ✅ Trail Return applies loot exactly once; a rejected Party grant leaves no partial payout (`TestTrailExpedition`); save/restart persistence (`TestSaveGame`).
- ✅ The authored fund objective (`fund_objective_id`) completes when the confirmed Trail Return raises the separate fund to its 200 target, and stays incomplete below it (`TestQuests`, `TestTrailExpedition`, `TestBankRobberyFlow`). The definition requires a fund objective whenever `fund_target` is positive.
- ✅ Ending the Trail discards the expedition domain's generated Location ids/cleared state and pending loot; a later domain expedition does not reuse them (`TestTrailExpedition`). Production Overworld area removal, saved descriptors/sessions and fresh world reseeding are proven by `TestExpeditionLocations`.
- ✅ B3.5a: `TestGeneratedLocationSession` and `TestGeneratedLocationFlow` prove deterministic reconstruction independent of generation order, persisted discovery/depletion, deferred initialization/checkpoint readiness, repeated safe crossings, camera limits and explicit Overworld return; save/restart suites prove static generated-session resume.
- ✅ B3.5b: `TestHerbPicking` and `TestExpeditionLocations` prove Clean Cut results/cancellation, persistent sources, one fully validated atomic duplicate-safe harvest command, three shared-input Locations, departure seeding, stream-safe spawn/despawn, exact return and fresh expeditions.
- ✅ Every Bank Robbery cutscene declares Wyatt Garrett once; no cutscene carries a separate Law Keeper actor (`TestBankRobberyContent`).
- ✅ Wyatt Garrett's pre-reveal dialog is labelled `????` and switches to his name at the introduction line; the `Law Keeper` label never renders (`TestBankRobberyContent`).
- ✅ `rob_the_snakeflats_bank` pays 500 once; no other objective pays money (`TestQuests`, `TestTrailExpedition`, `TestBankRobberyFlow`).
- ✅ Journal shows multiple Next objectives and the fund balance; objective history is the progression display (`TestQuests`, `TestQuestsTab`).
- ✅ The Journal's Map tab renders no quest badge for the Clearwater Grove expedition objective, and its Quests row has no map action (`TestQuests`, `TestQuestsTab`).
- ✅ Save/restart mid-quest, New Game reset and legacy save migration (`TestSaveGame`, `TestNewGameReset`, `TestSaveRestart`, `TestPrologueFlow`).
- ✅ Cutscene setting, actor-name, actor-position, action-shot, speaker-label and map-target lint; a Clearwater Grove expedition objective that carries a map target fails (`TestContentLint`, `TestQuests`).
- ✅ Cutscene trigger contract: `nextCutscene` chains play in order with no overlap triggers, after-fight beats stay inert on defeat/flee, and the Lazysprings-entry join only fires once the join objective is available (`TestBankRobberyContent`, `TestQuestTriggers`, `TestBankRobberyFlow`). Triggers resolve their owning Location, pregenerated interiors host cutscenes, and the Town's authored arrival beat plays on any entry approach. Authored scene doors carry the floating marker and an explicit prompt.
- ✅ Entry beats play before their Location loads: the saloon and bank `SceneDoor.entryBeats`, the Lazysprings/ranch/Snakeflats chunk `locations` entries and the confirmed Trail Return route through `Cutscene.playEntryBeat()`; the in-Location triggers remain as fallbacks (`TestBankRobberyContent`, `TestBankRobberyFlow`).
- ✅ Active Clearwater Grove expedition Locations draw temporary Journal map markers from their saved descriptor anchors, independent of the quest-marker path (`TestOverworldMapTab`).
- ✅ The herb anchors are authored in the three chunks surrounding Lazysprings, the generated-map arrival search falls back to the nearest walkable interior tile, and the player-body entrance hitboxes/markers are covered (`TestExpeditionLocations`).
- ✅ Lazysprings has one saloon entrance at the saloon building; its `SceneDoor` targets `Lazysprings Saloon`, the placeholder General Store vendor door is gone, and the temporary `(150, 43)` entrance is removed (`TestBankRobberyContent`, `TestBankRobberyFlow`).
- ✅ Full Lazysprings → parallel fork → Clearwater Grove expedition → Lazysprings return join → Snakeflats → Lazysprings Bank Robbery flow (`TestBankRobberyFlow`): real arrival/plan/join/bank/escape cutscenes, the ranch standoff and Sheriff ambush Shootouts, three harvested Clearwater Grove expedition Locations, the confirmed Trail Return and the final saloon beat.
- ✅ `Docs/Quests.md`, `Testing.md`, this plan, `Next Steps Implementation Plan.md`, `Implementation Gaps.md` and the Journal/Quests design doc updated for B1–B5.

## Acceptance criteria for the first playable pass

- Bank Robbery starts once after Pistoleros Regroup and never starts from a synthetic follow-up.
- Objectives 3 and 4 can be completed in either order or interleaved.
- Objective 5 is locked until both branch objectives are complete.
- The Bank Robbery fund is separate from Party money and is funded only by the Clearwater Grove expedition/Bank Robbery minigame.
- Party starts with 25 money.
- The bank robbery objective pays exactly 500 Party money; no other Bank Robbery objective completion pays money.
- `get_horses_from_texas_freedom` completes visibly in objective history.
- The Texas Freedom fight ends after surviving 12 full rounds and advances the ranch objective.
- The quest is idempotent: replaying a cutscene or duplicate result cannot double-complete an objective, double-pay 500, or duplicate Trail Return loot.
- Rewards, minigame payouts and Trail Return conversions are blocked Off Trail.
- Lazysprings has exactly one saloon entrance, at the saloon building; it opens `Lazysprings Saloon` through `SceneDoor`, and no door at that location routes to the General Store vendor.
- Generated Clearwater Grove expedition Locations exist only while their expedition is active and disappear when the Trail is finished; a later expedition never reuses them.
- The three Clearwater Grove expedition Locations share Clearwater Grove's existing input scenes/WFC model and one shared `ClearwaterGroveExpedition` definition extending its production generation configuration and generated 75-chunk layout at 32×64; every chunk spawns all three trail herbs within their rarity-driven counts, and they save deterministic Overworld anchors plus expedition-owned sessions. Each Location keeps a unique internal runtime id (`ClearwaterGroveExpedition1..3`), while the Journal displays Clearwater Grove without numbering. Chunk streaming, save/Continue and Trail end cannot duplicate or strand their areas.
- Clean Cut emits bounded 4–12-unit results without mutating economy state. Cancelling or failing to launch leaves the plant available; one accepted result appends pending quest loot and depletes its stable source atomically, and a duplicate result grants nothing.
- Generated Clearwater Grove expedition Locations exist out on the Overworld and draw temporary "Clearwater Grove" markers on the Journal's Map tab while their expedition is active; `raise_robbery_funds` still has no quest badge or map action, and the markers disappear at Trail end.
- The Law Keeper is Wyatt Garrett — the same actor data and sprite — and no cutscene declares a separate Law Keeper character.
- Wyatt Garrett's dialog is labelled `????` until he introduces himself as Deputy Marshal, then by name; the Law Keeper label never appears.
- The dialogue data has canonical names, positions and executable staging for every action beat.
- Content lint fails if a wired Bank Robbery setting, actor, encounter or map target is missing.

## Resolved review decisions

1. **Fund direction:** Bank Robbery Clearwater Grove expedition/minigame earnings go to the Bank Robbery fund; other earnings, such as Shootout or Event loot, go to the Party fund.
2. **Fund target:** 200.
3. **Minigame scope:** Bear Hunt and Gold Rush belong to later quests; Bank Robbery has new herb minigame content. Poker is available at all Towns and allows a limited wager from Party funds, with a chance to win or lose money; it does not feed the quest fund.
4. **Location/content authoring:** Snakeflats, Texas Freedom Ranch and the herb content are authored and implemented; no brewery Location is required.
5. **NPC art:** Texas Freedom, the Snakeflats Sheriff and the Bank Assistant art is authored and wired through `Data/Actors`/animation-registry entries. The Law Keeper is Wyatt Garrett, so he reuses Wyatt's existing sprite and actor entry and gets no separate art.
6. **Ranch outcome:** Texas Freedom is a mini-boss fight. The objective is to survive 12 full rounds, using the existing `survive_rounds` win condition.
7. **Temporary Clearwater Grove expedition Locations:** the generated Clearwater Grove expedition Locations disappear when the Trail is finished. They are never permanent Overworld map entries, and each new expedition reseeds instead of revisiting cleared Locations.
8. **Law Keeper identity:** the Law Keeper is Wyatt Garrett — the same character and sprite. The duplicate Law Keeper actor in `OutsideBank` and `AfterFight` is merged into Wyatt Garrett and the Law Keeper's lines become his.
9. **Wyatt Garrett's speaker label:** dialog shows `????` for Wyatt Garrett until his introduction line, then `Wyatt Garrett`. The actor is always Wyatt Garrett and the label is authored per shot; the Law Keeper label never reaches the screen.
10. **No Clearwater Grove expedition quest badge, temporary map markers only:** `raise_robbery_funds` has no map target, so `getCurrentMapMarkers()` publishes nothing for it (no quest badge, no "Show on map" navigation) and its Quests row has no map action. While an expedition is active, the Journal map draws temporary "Clearwater Grove" markers from the saved descriptor anchors; they disappear at Trail end and never enter the manifest.
11. **Herb art:** Golden Alexander, Bee Balm, St John's Wort and Yarrow are authored — 12×12 world sprites in `Assets/Interactables/` and 24×24 variants in `Assets/Quests/` — and are wired into Clean Cut and the quest-loot flow. Dedicated Overworld entrance art is implemented with `Assets/Icons/ClearwaterGroveIcon.png` instead of the former shared Yarrow `FloatingIcon` texture.
12. **Trail Return timing:** the conversion runs at the Trail boundary while the Trail reward gate is still open. `TrailExpedition.confirmTrailReturn()` therefore requires an active expedition, pending loot and `Locations.canGrantLoot()`, and records the expedition's return Town so a mismatched Town is refused. The B3 return trigger shows the screen before the Town entry ends the Trail; if the Trail ends unconfirmed, the expedition and its loot are discarded exactly like the generated Locations.
13. **No brewery Location:** `BreweryAfterMoney` plays on entering Lazysprings immediately after the confirmed Trail Return loot screen, gated on `prepare_for_snakeflats` availability (fund 200 **and** the ranch branch). There is no brewery Location, door, interaction or prop art to author; the trigger is the Lazysprings entry point.
14. **Sequential chaining:** "after previous cutscene" beats (`TexasFreedomEscape`, `OutsideBank`, `WGLeavesWithGwyneth`) are `nextCutscene` data links, not `Area2D` triggers. The interpreter commits the current cutscene and plays the linked one in the same cutscene scene; only the last beat of a chain lands through `nextLocation`.
15. **Shootout-owned objectives:** the ranch (`get_horses_from_texas_freedom`) and Sheriff (`escape_snakeflats`) objectives complete through their Shootout results, not through cutscene shots. After-fight cutscenes are narrative-only and victory-gated (`requiresObjectiveCompleted`), so defeat, flee or Vamoose cannot advance the story or replay a payout.
16. **Bank reward inside `InTheBank`:** the safe explosion and haul are staged inside `InTheBank`, which completes `rob_the_snakeflats_bank` and chains into `OutsideBank`. The authored 500 Party money reward therefore lands once through the completion command while On Trail, with no separate safe interaction to gate.
17. **Generated Location scope:** B3.5a implements Generated Location Polish Phases 0–1; B3.5b implements Phase 2 and the production expedition content. Larger chunks/worker isolation, full paths/vegetation and the overview map are Phase E, not hidden B3.5 acceptance work. B4 starts after both B3.5 stages.
18. **Clearwater Grove expedition WFC inputs:** all three Clearwater Grove expedition Locations reuse the existing Clearwater Grove input scenes, WFC model, production generation configuration and generated layout without cloning them, through one shared `ClearwaterGroveExpedition` definition. They do not have per-location generation definitions or herb identities; every chunk spawns all three trail herbs with rarity-driven counts. Each Location keeps a unique internal runtime id (`ClearwaterGroveExpedition1..3`), session id and Overworld anchor, while the Journal shows Clearwater Grove without numbering; all three use 32×64 chunks and the production 75-chunk layout, and the former per-location aliases were removed.
19. **Herb minigame replacement:** Clean Cut supersedes the retired `HerbGathering` payout prototype. Persistent source ids, cancellation without depletion, held result acknowledgement and one atomic harvest-plus-depletion command are implemented; no second prototype/economy path remains.
20. **Lazysprings saloon entrance:** the former `SaloonDoor` vendor placeholder at the saloon building `(294, 266)` is now the `SceneDoor` to `Lazysprings Saloon`, and the temporary `Entities/SaloonEntrance` at `(150, 43)` is removed. There is one saloon entrance at the building.
