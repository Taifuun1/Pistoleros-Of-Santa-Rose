# Quests tab

The Journal's Quests tab tells the player which quests are active or completed, what has already happened, and what to do next. It also provides navigation from a current objective to the same quest target on the Overworld map.

The canonical story sequence and dialogue sources for the prologue and five main quests are documented in [Canonical quests](../../Quests.md). This document describes the runtime quest model and Journal UI, not the full story outline.

## Current status

Typed quest definitions live in `Data/Quests/`, and `Globals/Quests.gd` owns validated catalog loading, runtime state, Journal projections, current-objective queries, Map markers, authored objective rewards (money plus atomic item/resource/legendary payloads) and a versioned save snapshot. `Globals/QuestFund.gd` owns the separate per-quest fund balances and `Globals/TrailExpedition.gd` owns the Trail-scoped expedition and Trail Return state. `UI/Journal/Tabs/QuestsTab.*` renders the read-only Active/Completed master/detail view against an injectable quest provider and an injectable fund provider. The shell routes **Show on map** through `Journal.showOnMap()`, and `MapTab.focusQuestTarget()` selects the exact quest/objective marker.

`pistoleros_regroup` is the playable tutorial: New Game starts in Finch Pond, five premade Locations form the chain, four party members are recruited through cutscene shots, the Littlehill Approach Shootout owns `find_morrison`, and the final cutscene completes the quest. All tutorial objectives are intentionally targetless. The production catalog also contains `bank_robbery` with its B2 economy and B3–B5 content: the fork/join definition, the 200-unit fund with its authored `raise_robbery_funds` fund objective, the 500-money bank reward, the Trail expedition and Trail Return screen, the repaired 12-cutscene arc with canonical actor names and `????` Wyatt labels, 12 setting stages, the saloon/ranch/Snakeflats/bank Locations, the two quest encounters, the authored trigger contract (Overworld arrival, Lazysprings join, victory-gated after-fight beats), the new Overworld anchors/map targets, the B3.5a generated-Location foundation, the B3.5b three shared-input Clearwater Grove expedition Locations with persistent herbs and Clean Cut, and the B4 particle explosion. `TestBankRobberyFlow` drives the complete production quest end to end.

Automated coverage lives in `Tests/TestQuests.gd`, `TestQuestRewards.gd`/`.tscn`, `TestQuestsTab.gd`/`.tscn`, `TestQuestTriggers.gd`/`.tscn`, `TestTrailExpedition.gd`/`.tscn`, `TestPrologueFlow.gd`/`.tscn`, `TestEncounterFlow.gd`/`.tscn`, `TestJournal.gd`, `TestOverworldMapTab.gd` and `TestSaveGame.gd`/`TestSaveRestart.gd`. Final visual and controller sign-off remains manual.

## Current design decisions

- Support multiple known active and completed quests. The domain exposes every available objective: an objective is available while incomplete and all authored prerequisites are complete. The Quests tab renders one Next row per available objective, in authored order, with a map action only on rows that carry a target.
- Treat every targeted available objective as current for Map purposes: each publishes its own marker. There is no separate tracked-quest setting.
- Build progress history from completed objectives in completion order. Do not add a second narrative-event feed.
- Keep the tab read-only. Gameplay advances quests through domain commands; the Journal never starts, completes, abandons, or resets them, and it never moves fund money.
- Show a quest's separate fund balance (`Bank Robbery Fund: X / 200`) only while that quest is active and authors a `fund_target`; the balance comes from the fund provider, the target from the quest projection.
- Use a two-pane Active/Completed master list and quest detail view, with scrolling and keyboard/controller focus at 640×360.
- Keep runtime state in the `Quests` autoload across scene changes, with a versioned `exportState()`/`importState()`/`resetForNewGame()` snapshot. Quest progress persists through `Globals/SaveGame.gd` and restores after an application restart; the tab owns no save representation.
- Grant every objective reward inside `completeObjective()`: money plus item/resource/legendary payloads are one command, gated by the Trail reward state, capacity-checked and committed all-or-nothing, and refused rather than partially applied.

## Scope and requirements

### In scope

1. **Known quest list**
   - Show known active quests under **Active** and completed quests under **Completed**. Undiscovered quests and future objectives are not revealed.
   - Show a quest/state icon and title in each row. Use deterministic authored order, with stable quest id as a tie-breaker; do not depend on Dictionary iteration order.
   - Select an active quest by default. If none is active, select the first completed quest. Preserve the selected quest id across refreshes while that quest remains known.
   - Selection is UI-only. It does not change quest progress, choose a Map target, or mark anything as read.

2. **Quest details and progress**
   - Show the selected quest's title, active/completed state, and short summary.
   - For an active quest, prominently show **Next** with one row per available objective, in authored order. Each row shows its own objective text and, when that objective authors a target, its own **Show on map** action. An objective without a target (the generated Clearwater Grove expedition) still shows its row but has no map action.
   - When the quest authors a `fund_target`, show its separate fund balance row (**Bank Robbery Fund: X / 200**) under Next. The balance is read through the fund provider and never from Party money.
   - Show **Progress** as completed objective entries in completion order, oldest first, so the player can reconstruct what happened.
   - For a completed quest, retain the full progress history, show a completed state instead of any next objective or fund row, and provide no current-target action.
   - Do not show upcoming objective text, hidden conditions, cutscene scripts, rewards, level/rarity, or implementation ids as quest progress.

3. **Current objective and Map navigation**
   - Provide **Show on map** only for an active current objective with a non-empty stable `target_id`.
   - Route the action through `Journal.gd`; the Quests tab must not instantiate, find, or manipulate Map nodes.
   - Select and focus the exact corresponding current quest marker. Merely selecting a quest in the list must not pan the Map or alter its markers.
   - Use the same authoritative quest state as the Map's `getCurrentMapMarkers()` provider. Never infer targets from objective text, `Locations.currentQuest`, cutscene names, or actor positions.

4. **Live, authoritative state**
   - Read quest projections from the quest service on activation and when its state changes while the tab is active.
   - Refresh the details after objective advancement or quest completion without duplicating history entries or retaining a completed objective as current.
   - Keep only UI selection/focus state in the tab. Do not maintain a second quest journal, progress history, or save representation.
   - Opening, browsing, refreshing, or closing the Journal must not advance triggers, consume events, change RNG, or otherwise mutate gameplay.

5. **Input, readability, and states**
   - Support mouse and keyboard/controller selection, scrolling, and **Show on map**. Expose the quest list through `getFocusTarget()` so the shell's TabBar-down handoff works; `ui_cancel` follows the shell's existing back-out behavior.
   - Use the shared theme and 12px UI font at the 640×360 reference viewport. Long titles, summaries, objective text, and histories scroll or wrap; never shrink text to fit.
   - Distinguish active, current, and completed states with icons plus text/shape, not color alone. Hover tooltips may supplement but cannot replace visible labels or focus behavior.
   - Show **No quests yet** when the valid journal is empty, and **Quest data unavailable** when state cannot be read. Neither state may contain sample quests or placeholder objectives presented as live data.

### Out of scope

- Accepting, abandoning, restarting, or manually tracking quests.
- Quest filters, categories, search, main/side-quest presentation, or a separate tracked-quest HUD.
- Optimal objective ordering hints, counters, optional objectives, failure/retry states, or timed objectives. Parallel branches and prerequisite joins are supported by the current dependency model; arbitrary branching trees and a second quest engine are not.
- Narrative-only log entries unrelated to completed objectives. The model can be extended later without making the UI parse dialogue.
- Reward display/claiming and links to Inventory or Character.
- Location/dungeon maps, routes, moving-actor targets, fast travel, or quest-target tracking on foot.
- Save/load format and migration of existing cutscene flags: the quest snapshot participates in the disk save service, but the tab owns no file format, slot management, or migration UI.
- Bulk conversion of existing cutscene data into quests. Production quest content should be introduced as small, explicitly wired vertical slices.

## User experience and layout

Use a master/detail layout rather than nested tabs, so Active and Completed remain part of one straightforward focus order:

```text
QuestsTab (Control)
├── ContentView (HBoxContainer)
│   ├── QuestListPanel (PanelContainer)
│   │   └── QuestListScroll (ScrollContainer)
│   │       └── QuestList (VBoxContainer)
│   │           ├── ActiveHeader
│   │           ├── ActiveQuestRows       # Buttons created by script
│   │           ├── CompletedHeader
│   │           └── CompletedQuestRows    # Buttons created by script
│   └── QuestDetailPanel (PanelContainer)
│       └── DetailLayout (VBoxContainer)
│           ├── TitleLabel
│           ├── QuestStateLabel
│           ├── SummaryLabel
│           ├── NextPanel                 # hidden for completed quests
│           │   └── NextLayout (VBoxContainer)
│           │       ├── NextHeader (CurrentQuestIcon + "Next")
│           │       └── NextEntries      # one label + optional Show on map per objective
│           ├── FundPanel                 # hidden unless an active quest authors a fund target
│           │   └── FundLabel             # "Bank Robbery Fund: X / 200"
│           └── ProgressScroll (ScrollContainer)
│               └── ProgressLayout (VBoxContainer)
│                   ├── ProgressHeader
│                   └── ProgressEntries   # rows created by script
└── StateView (CenterContainer)           # hidden when ContentView is usable
    └── StateLayout (VBoxContainer)
        ├── TabSprite
        └── StateMessageLabel
```

The list should take roughly one third of the usable width, leaving most space for readable quest text. Exact dimensions and art are an implementation/visual-review concern. Empty section headers may be omitted, but Active precedes Completed whenever both exist.

The next objective remains visually distinct from history. Completed steps use completed-state icons; the current objective uses the current-quest icon. The detail view must not display a fake empty next objective for completed quests.

On refresh, retain selection, focus, and scroll positions where practical. If the selected quest is no longer known, use the default selection rule rather than displaying stale details. Quest updates should rebuild only the affected presentation where practical, but correctness and authoritative re-reading take priority over fine-grained UI caching.

### QuestsTab script contract

The static containers, labels, buttons, and state views above live in `QuestsTab.tscn`; only quest rows, Next rows and history entries are built dynamically. Do not call `JournalTab.showStateMessage()` after building this scene because it frees all root children. Toggle `ContentView`/`StateView` and set `StateMessageLabel` instead.

`QuestsTab.gd` exposes this test and integration surface:

```gdscript
signal showOnMapRequested(request: Dictionary)

var questProvider: Node = null # Fake provider in tests; null means /root/Quests.
var fundProvider: Node = null  # Fake fund provider in tests; null means /root/QuestFund.
var _selectedQuestId := ""
var _entriesById: Dictionary = {}
var _questRows: Dictionary = {}   # quest_id -> Button
var _nextRows: Array[Dictionary] = [] # { objective_id, target_id, label, button }
var _connectedProvider: Node = null

func refreshTab() -> void
func setTabActive(tabActive: bool) -> void
func getFocusTarget() -> Control
```

A quest provider implements `isQuestDataAvailable()`, `getQuestJournalEntries()`, and `questStateChanged(questId)`. A fund provider implements `getFund(questId)` and optionally `fundChanged(questId)`. `_resolveQuestProvider()` and `_resolveFundProvider()` return the injection or the autoload only while inside the tree. Activation connects each provider once and stores it; deactivation and `_exit_tree()` disconnect them. `_onQuestStateChanged(_questId)` and `_onFundChanged(_questId)` refresh only while active.

`refreshTab()` performs this sequence:

1. Resolve the provider and show **Quest data unavailable** if it is missing or unavailable.
2. Read and defensively validate the entry array. Skip malformed rows with warnings; if the selected entry is malformed, show the unavailable detail state rather than stale content.
3. Rebuild Active/Completed rows in provider order using a shared `ButtonGroup`. Rows are focusable `Button`s with left-aligned icon/text, full-title tooltips, and a `pressed` connection bound to `quest_id`.
4. Preserve `_selectedQuestId` when still valid; otherwise select the first active entry, then the first completed entry, then no selection.
5. Render title, state, summary, one Next row per available objective (each with its own map action when targeted), the fund row when authored and active, and history. Hide `NextPanel` and `FundPanel` for completed entries and build no map action for a targetless objective.
6. Restore list/detail scroll values and focused row when those Controls still exist. If selection disappeared, focus the replacement only when focus was already inside this tab.

`getFocusTarget()` returns the selected quest row, or the first row if no selected row exists; it returns `null` for empty/unavailable states. Wire row-right focus to the first Next action when one exists and otherwise to the focusable `ProgressScroll`; wire each Next action's left focus back to the selected row and its top/bottom focus to the adjacent action or `ProgressScroll`. Rely on standard `ui_accept`, scrolling, and shell cancel behavior—no new input actions.

Pressing a Next row's **Show on map** constructs a new request Dictionary from that row's objective and emits `showOnMapRequested`. It does not call `Quests` commands or retain a Map reference. `canCloseTab()` stays inherited and `true`.

## Authoritative quest model

### Authored resources

Use typed Resources rather than anonymous cutscene-style Dictionaries. Objective Resources are sub-resources of each quest `.tres`; the catalog is the only runtime loading entry point.

`Data/Quests/QuestObjectiveDefinition.gd`:

```gdscript
extends Resource
class_name QuestObjectiveDefinition

@export var objective_id: String = ""
@export_multiline var objective_text: String = "" # Next text.
@export_multiline var history_text: String = ""   # Added after completion.
@export var map_target_id: String = ""             # Optional manifest id.
@export var prerequisite_objective_ids: Array[String] = [] # Must complete first.
@export var reward_money: int = 0                  # Party money, granted once on completion.
@export var rewards: Array[Dictionary] = []       # [{ kind, definition_id, quantity }], granted with reward_money.
```

`Data/Quests/QuestDefinition.gd`:

```gdscript
extends Resource
class_name QuestDefinition

@export var quest_id: String = ""
@export var title: String = ""
@export_multiline var summary: String = ""
@export var sort_order: int = 0
@export var fund_target: int = 0                   # Separate quest fund; 0 means none.
@export var fund_objective_id: String = ""         # Completes when the fund reaches fund_target.
@export var objectives: Array[QuestObjectiveDefinition] = []

func validate() -> Array[String]
func objectiveIndex(objectiveId: String) -> int # -1 when absent.
func objectiveById(objectiveId: String) -> QuestObjectiveDefinition # null when absent.
func prerequisitesMet(objectiveId: String, completedObjectiveIds: Array) -> bool
func availableObjectiveIds(completedObjectiveIds: Array) -> Array[String]
```

`Data/Quests/QuestCatalog.gd` and `Data/Quests/QuestCatalog.tres`:

```gdscript
extends Resource
class_name QuestCatalog

@export var definitions: Array[QuestDefinition] = []

func validate() -> Array[String]
```

Validation returns all human-readable errors, not only the first. Require at least one objective per quest; non-empty trimmed text; unique `quest_id` values across the catalog; unique `objective_id` values within a quest; and `quest_id`/`objective_id` values accepted by `String.is_valid_identifier()`. Use snake_case by convention. `sort_order` need not be unique. Map-target existence is checked against `OverworldMapData` in the production-data test, keeping the Resources independent of map generation.

Prerequisites are validated as a dependency DAG: every `prerequisite_objective_ids` entry must name an authored objective in the same quest, an objective cannot require itself, a list cannot repeat an id, at least one objective must have no prerequisites (the entry objective), and the graph must be acyclic. Authored objective order drives projection, marker and "first available" order; availability comes only from prerequisites. The prologue authors a linear prerequisite chain, while Bank Robbery authors a fork/join.

Production quest Resources live in `Data/Quests/Definitions/`: the five-objective linear `PistolerosRegroup.tres` and the data-only `BankRobbery.tres` fork/join definition. Test quests are built in memory and are not added to the production catalog.

### Runtime ownership and commands

`Globals/Quests.gd` is the autoloaded `Node` that exposes:

```gdscript
signal questStateChanged(questId: String)

const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"

var _definitions: Dictionary = {} # quest_id -> QuestDefinition
var _states: Dictionary = {}      # quest_id -> mutable state Dictionary
var _dataAvailable := false

func _ready() -> void
func loadCatalog(catalog: QuestCatalog) -> bool
func isQuestDataAvailable() -> bool
func startQuest(questId: String) -> bool
func completeObjective(questId: String, objectiveId: String) -> bool
func completeCurrentObjective(questId: String, objectiveId: String) -> bool # Compatibility first-available wrapper.
func getQuestJournalEntries() -> Array[Dictionary]
func getCurrentMapMarkers() -> Array[Dictionary]
func hasActiveQuest() -> bool
func getAvailableObjectiveIds(questId: String) -> Array[String]
func getAvailableObjectives(questId: String) -> Array[QuestObjectiveDefinition]
func isObjectiveAvailable(questId: String, objectiveId: String) -> bool
func getCurrentObjectiveId(questId: String) -> String # First available.
func isCurrentObjective(questId: String, objectiveId: String) -> bool # Deprecated alias of isObjectiveAvailable().
func isQuestKnown(questId: String) -> bool
func isObjectiveCompleted(questId: String, objectiveId: String) -> bool
func getCurrentObjectiveText(questId: String) -> String
func getCurrentObjectiveTarget() -> String
func getQuestFundTarget(questId: String) -> int
func getObjectiveRewardMoney(questId: String, objectiveId: String) -> int
func getObjectiveRewards(questId: String, objectiveId: String) -> Array
func exportState() -> Dictionary
func importState(state) -> Dictionary
func resetForNewGame() -> void
```

`_ready()` loads `CATALOG_PATH` once. `loadCatalog()` is the initialization/test seam: validate the complete catalog before exposing it. On success, populate definitions, clear runtime state, and set `_dataAvailable = true`; on failure, clear both and set it to `false`. A missing, wrongly typed, or invalid catalog is unavailable; do not run with a partially loaded story. An empty valid catalog is available and produces the **No quests yet** UI. Tests instantiate `Quests.gd` without adding it to the tree, then call `loadCatalog()` with an in-memory catalog, avoiding production autoload state.

A state entry has exactly this shape:

```gdscript
{
    "status": STATUS_ACTIVE, # or STATUS_COMPLETED
    "completed_objective_ids": [],  # completion order; no duplicates
}
```

`startQuest()` fails without changing state when data is unavailable, the definition is absent, or the quest is already known. On success it creates an active state with no completed objectives and emits `questStateChanged` once; the authored entry objective (the one without prerequisites) is available immediately.

`completeObjective()` completes any available objective: the quest is active, the objective is authored and incomplete, and every prerequisite is already completed. It grants the objective's authored money and item/resource/legendary rewards through the live Party service in the same command: Trail eligibility is checked first, then `Party.grantRewards()` pre-checks inventory capacity and commits money plus every item together. Any refusal (Off Trail, missing Party service, invalid reward content, full inventory or insufficient slots) leaves the objective incomplete and Party state unchanged, so quest state and payout can never disagree. On success it appends that id in completion order and marks the quest completed when the last objective is complete. It emits once. Unknown, duplicate, unavailable, reward-rejected and wrong-quest calls return `false` without mutation or a signal. Parallel objectives may therefore complete in any order, and a join objective only completes after both branches. `completeCurrentObjective()` is a compatibility wrapper that only completes the quest's first available objective for callers that own a single available objective; new content uses `completeObjective()`. There is no generic UI-accessible Dictionary editor.

`getAvailableObjectiveIds()`, `getAvailableObjectives()` and `isObjectiveAvailable()` expose the whole available set in authored order and are the primary world-trigger queries. `getCurrentObjectiveId()` is a read-only compatibility query returning the first available id; `isCurrentObjective()` is a deprecated alias of `isObjectiveAvailable()`, not a first-only check. All derive from the same active state on every call, emit nothing and do not expose the mutable state Dictionary. Only the owning gameplay result may call `completeObjective()`.

`exportState()` writes format version 2 (`status` plus `completed_objective_ids`); availability is derived from the ids and the authored prerequisites, so it is never persisted. `importState()` also accepts version-1 linear snapshots (`current_objective_id` plus a completed prefix): they are validated against the authored chain, migrated to the version-2 shape and re-exported as version 2. Any payload that skips a prerequisite or carries unknown keys is rejected without touching live state.

`Locations.currentQuest` remains a location scene-selection string. `Cutscene.playedCutscenes` is not objective state, and `currentMainQuestLevel` remains unchanged and outside the journal projection.

### Gameplay trigger boundary

The shot interpreter in `Cutscenes/Cutscene.gd` owns cutscene-driven progression; gameplay does not infer completion by scanning played-cutscene flags. It supports the `"quest"` shot object, dispatched to `_playQuestShot(data: Dictionary)`, with these payloads:

```gdscript
{ "object": "quest", "data": {
    "action": "start",
    "quest_id": "pistoleros_regroup",
}}

{ "object": "quest", "data": {
    "action": "complete_objective",
    "quest_id": "pistoleros_regroup",
    "objective_id": "find_gwyneth",
}}
```

The handler validates the action/required ids and calls only `Quests.startQuest()` or `Quests.completeObjective()`. A rejected command logs a content warning with its ids; it does not retry, mutate other state, or block the cutscene. A `complete_objective` shot that carries a money reward can therefore only succeed while the Trail reward gate allows grants; content must complete paid objectives from their On-Trail gameplay owner (for Bank Robbery, the Snakeflats bank Location and its `InTheBank` beat) rather than a Town cutscene. Like the existing camera/music shots, the quest shot leaves `wait` and `playerAction` unchanged and returns without calling `advanceScene()` itself; the existing `_process` loop advances exactly once on the next tick after either success or rejection. It does not load scenes or change `Locations.currentQuest`. Other gameplay systems call the same commands directly when they own progression; the Journal never emits these shots itself.

Shootout-owned objectives use `Location/Entities/Quest/QuestEncounterTrigger.*` rather than a cutscene shot. The authored trigger carries stable quest/objective ids plus encounter path and canonical Zone, and remains activatable only while `Quests.isObjectiveAvailable()` reports that objective available. It carries an empty `interactionPrompt`, so it shows no world-space quest text (the Journal owns objective text) while its floating arrow stays and the shared director still shows the interact icon above the player once the trigger is selected. Activation asks `SceneManager.launchShootout()` to validate one `source: "quest"` request whose `progression` carries `questId` and `objectiveId`. SceneManager owns the result lifecycle: after Party/belt results have committed exactly once and the player acknowledges victory, its stored request calls `Quests.completeObjective()` once. Fleeing, defeat, Vamoose and invalid requests do not complete the objective. The trigger never edits quest state and the Journal never launches it.

Littlehill Grove currently uses that boundary for `pistoleros_regroup:find_morrison`. Its final cutscene retains only the subsequent `regroup_pistoleros_of_santa_rose` shot, giving each objective one authoritative completion owner.

Cutscene triggers are story-gated (`Globals/Cutscene.gd::canPlayCutscene()`): the first `complete_objective` shot per quest must target an available objective. `BaseLocation.playCutscene()` refuses otherwise and does not mark the cutscene played, so a beat cannot be consumed before its owning gameplay (for Littlehill Grove, the Littlehill Approach Shootout) has advanced the quest. Tutorial Location exits additionally carry `requiresCutscene` (`Nodes/Exit/Exit.gd`): a locked exit stays inert until that Location's cutscene has played, and Littlehill Grove's Overworld exit waits for the final cutscene. This prevents a beat from being consumed by walking past its trigger or by a cutscene whose required completion is not yet available.

### Read APIs and projections

```gdscript
func getQuestJournalEntries() -> Array[Dictionary]
func getCurrentMapMarkers() -> Array[Dictionary]
```

`getQuestJournalEntries()` projects known states onto their definitions:

```gdscript
{
    "quest_id": String,
    "title": String,
    "summary": String,
    "status": "active" | "completed",
    "sort_order": int,
    "history": [{ "objective_id": String, "text": String }],
    "current_objectives": [{           # every available objective, authored order
        "objective_id": String,
        "text": String,
        "target_id": String,           # empty when there is no Map target
    }],                                # empty Array for a completed quest
    "fund_target": int,                # authored separate-fund target; 0 means none
}
```

History text comes from each completed objective's `history_text`; each Next text comes from an available objective's `objective_text`, and every available objective is projected, so a fork produces two entries. Upcoming objectives whose prerequisites are incomplete are absent. Sort quests by `(sort_order, quest_id)` before returning, and sort each history by `completed_objective_ids`, not definition order alone. Build new Dictionaries/Arrays for every result so mutating a returned projection cannot alter service state. The fund *balance* is not part of this projection: the Journal reads it from `Globals/QuestFund.gd`, which keeps the quest domain free of economy state.

`getCurrentMapMarkers()` implements the existing [Overworld Map](Overworld%20Map.md) contract:

```gdscript
{
    "quest_id": String,
    "objective_id": String,
    "target_id": String,
    "icon": "quest_current",
}
```

Iterate in the same deterministic quest order. Include only active current objectives with non-empty `map_target_id`; completed quests and targetless objectives produce no entry. Both read APIs derive from `_states` on every call—neither caches a separate projection. Unavailable data returns empty arrays, while `isQuestDataAvailable()` lets the Quests UI distinguish that case from a valid empty journal.

## Quest fund, Trail expedition and rewards

Bank Robbery raises its own money, so quest progress owns three additional
contracts (implementation: [Bank Robbery Implementation Plan](../Iterative/Bank%20Robbery%20Implementation%20Plan.md)):

- **`Quests`** authors the reward and the fund target: `QuestDefinition.fund_target`
  (200 for Bank Robbery, 0 means no fund), `QuestDefinition.fund_objective_id`
  (the objective that completes once the fund reaches the target;
  `raise_robbery_funds` for Bank Robbery),
  `QuestObjectiveDefinition.reward_money` (500 on `rob_the_snakeflats_bank`,
  0 elsewhere) and `QuestObjectiveDefinition.rewards` (typed-Dictionary entries
  `{ "kind": "item"|"resource"|"legendary", "definition_id": String, "quantity": int }`,
  validation-checked against `ItemCatalog` and `LegendaryData`). A positive
  `fund_target` requires a known fund objective. Read-only queries are
  `getQuestFundTarget()`, `getFundObjectiveId()`, `getObjectiveRewardMoney()`
  and `getObjectiveRewards()`; completion is the only writer, and
  `tryCompleteFundObjective()` is the fund-specific entry point.
- **`Globals/QuestFund.gd`** owns `quest_id -> fund units` balances with
  `getFund()`, `addFromTrailLoot(questId, amount, sourceId)`, `spend()`,
  `exportState()`/`importState()` and `resetForNewGame()`. Fund money never
  touches `Party.money`, vendor spending or `Locations.minigamePoints`, and
  raising it is blocked while the world is Off Trail.
- **`Globals/TrailExpedition.gd`** owns the active expedition (`quest_id`,
  `return_town_id`, deterministic `seed`, generated `location_ids`,
  `visited`/`cleared` and pending Trail Return `loot`). `startExpedition()`
  requires an active Trail, `recordLoot()` is blocked Off Trail and
  `confirmTrailReturn()` converts quest-tagged loot into fund units (1:1) and
  untagged loot into Party money exactly once, then asks
  `Quests.tryCompleteFundObjective()` for each funded quest so the authored fund
  objective completes when the target is reached. Ending the Trail discards the
  expedition, so generated Locations never carry over to the next one.

Rewards are transactional with completion: a reward-bearing objective stays
incomplete when the Trail gate, Party service, invalid reward content or
inventory capacity refuses the grant, and an objective's reward is paid at most
once because the completion itself is idempotent. Money is granted alongside
authored item (`consumable`/`map` catalog definitions), resource (`resources`
catalog definitions) and legendary (`Data/Items/LegendaryData.gd` keys, quantity
1) payloads through `Party.grantRewards()`, which pre-checks capacity and commits
all items plus money together or changes nothing. A full inventory leaves the
objective available to retry after freeing slots; nothing is silently dropped.
Bank Robbery still authors only its 500-money reward.

## Map navigation contract

A marker's identity is `(quest_id, objective_id)`; `target_id` is only its resolvable Location/key-point anchor. Multiple current objectives may share an anchor, and a Location marker may occupy it too.

`QuestsTab.gd` declares and emits:

```gdscript
signal showOnMapRequested(request: Dictionary)

# Emitted payload; all three values are copied from the selected projection.
{
    "quest_id": String,
    "objective_id": String,
    "target_id": String,
}
```

When `Journal.gd` instantiates a tab, it checks `has_signal("showOnMapRequested")` and connects the signal once to `showOnMap()`. Lazy instantiation and `setTabDefinitions()` replacement therefore need no per-refresh signal wiring. The Quests tab never receives a Journal or Map reference.

Replace the shell's target-only method with:

```gdscript
func showOnMap(request: Dictionary) -> bool:
    if !isOpen:
        return false
    for key in ["quest_id", "objective_id", "target_id"]:
        if str(request.get(key, "")).is_empty():
            return false
    selectTab("map")
    var mapTab: Control = _tabInstances.get("map")
    if mapTab == null or !mapTab.has_method("focusQuestTarget"):
        return false
    return mapTab.focusQuestTarget(request)
```

Keep `MapTab.focusTarget(targetId: String)` unchanged for Location/POI navigation. Add a separate quest-specific path:

```gdscript
func focusQuestTarget(request: Dictionary) -> bool
func _questMarkerKey(questId: String, objectiveId: String) -> String
func _defaultQuestMarkerProvider() -> Array[Dictionary]

var questStateSource: Node = null          # Optional test injection.
var _connectedQuestStateSource: Node = null
```

`_startRuntime()` resolves the injected source or `/root/Quests`, connects `questStateChanged` once to `_onQuestStateChanged()`, and stores the source. `_stopRuntime()` disconnects and clears it. `_onQuestStateChanged(_questId: String)` calls `_refreshQuestMarkers()` only while active and built. Source replacement during a rebuild disconnects the old source first.

- `_questMarkerKey()` returns `questId + ":" + objectiveId`; `_questMarkers` uses that key, never `target_id`. Resource validation guarantees that neither identity component contains the separator. Each marker also stores all three ids as metadata for inspection/tests.
- `_refreshQuestMarkers()` rejects empty/non-identifier quest or objective ids, empty targets, and duplicate marker keys with warnings. It resolves `target_id` through `mapData.resolveLocation()` and creates no marker on failure.
- `focusQuestTarget()` validates the request, finds only the exact quest marker, centers/selects it, and returns `true`. It returns `false` without moving the map when absent; it never falls back to a Location or to another objective at the same anchor.
- `_defaultQuestMarkerProvider()` looks up `/root/Quests` only when the tab is inside the tree, checks `getCurrentMapMarkers()`, and returns an empty array when unavailable. An injected `questMarkerProvider` remains the test path.
- `MapTab.refreshTab()` remains the marker-refresh boundary. Selecting Map after a quest update re-reads the provider; no Quests-to-Map signal or cross-tab node path is introduced. A quest update while Map is active also calls `_refreshQuestMarkers()` through the same autoload `questStateChanged` connection lifecycle used for other runtime listeners, with no polling.

The navigation action is ephemeral: it does not track a quest, persist selection, advance progress, center the player, enter a Location, or close the Journal.

## Refresh lifecycle and failure behavior

- `refreshTab()` re-reads the full projection and reconciles the current selection. `setTabActive(true)` connects the quest-state signal once; `setTabActive(false)` disconnects it. No polling is needed.
- Activation always re-reads state, so a hidden tab needs no hidden signal work or mutable copy. Repeated opens and tab switches must not duplicate rows, connections, or focus handlers.
- An active update refreshes both the list and details, then preserves focus/scroll where practical. Objective advancement immediately changes Next and Progress; quest completion immediately removes Show on map.
- Map refreshes quest markers from the same state. The two tabs need not signal each other directly.
- A missing provider or unreadable journal shows **Quest data unavailable**. A valid empty array shows **No quests yet**.
- Invalid individual quest data logs its stable id and must not expose stale, partial, or invented details. Valid other quests may remain available; an invalid selected entry uses the unavailable detail state.
- An active quest with no resolvable current objective shows a data warning rather than a misleading next step. A current objective without any map target is still valid and simply has no Show on map button.
- `canCloseTab()` remains true: the tab has no modal editing or confirmation flow.

## Visual and asset direction

Reuse `Assets/UI/UI.tres`, the Journal panel language, and `Assets/Journal/QuestsIcon.png`. The required state assets are present:

- `Assets/Journal/CurrentQuestIcon.png` — the Next objective badge and Map's `QUEST_CURRENT_ICON`.
- `Assets/Journal/CompletedQuestIcon.png` — completed quest rows and completed history entries.

Use the existing `ActiveQuestIcon.png` for active quest-list rows. `InactiveQuestIcon.png` has no current role because inactive/undiscovered quests are not shown. Do not ship Active/Inactive as substitutes for the decided Current/Completed states. Icons supplement visible state text and must remain legible at the reference viewport.

Use normal Button/Control focus indicators on quest rows and Show on map. Focused rows scroll into view. Tooltips can show a full long title, but controller users must be able to read the title in the detail panel without hover. No new global input actions are required beyond the shell's existing navigation and accept/cancel conventions.

## Testing and acceptance

### Domain and data

- Validate unique, non-empty quest/objective ids; valid definition ordering; non-empty display/objective/history text; and current-objective references. Validate every non-empty `map_target_id` against the generated map manifest without copying coordinates into quest data.
- Starting a quest exposes its available objectives through domain queries and projects every available objective as a Next row; prerequisite-locked objectives stay hidden. Completing objectives appends history in order and advances the Next rows exactly once.
- Completing a reward-bearing objective grants its authored money, item,
  resource and legendary rewards once all together; a duplicate completion, an
  Off-Trail call, a missing Party service, invalid reward content or a full
  inventory leaves quest state, Party money and inventory unchanged.
- Reward validation rejects unknown kinds, ids, legendary keys, invalid
  quantities, non-unique legendaries, duplicate entries and unknown keys.
- The separate fund accepts trail loot only On Trail, converts exactly once through the Trail Return, persists through save/restart and clears on New Game.
- Duplicate or out-of-order trigger delivery leaves state unchanged. Completing the final objective produces a completed projection, preserves all history, and removes its current marker.
- Multiple active quests produce the expected current-marker array; objectives without targets and completed quests produce none.
- Journal projections cannot mutate service internals. Reading them has no gameplay side effects.

### Quests tab

- Active and Completed sections, deterministic ordering, default selection, selection preservation, progress text, Next rows, the fund row, and completed details match fake-provider fixtures.
- A fork renders one Next row per objective in authored order; a targetless row shows no map action and a targeted row emits only its own navigation request.
- Empty, unavailable, invalid-entry, no-active-quest, no-history, and no-map-target states are distinct and readable; no sample data appears as live state.
- Long titles/text and many quests/history entries remain usable at 640×360 with mouse and keyboard/controller scrolling and visible focus.
- TabBar-down enters the quest list; cancel returns to shell chrome before closing. Input does not leak to gameplay or switch shell tabs while navigating quest content.
- Repeated activation and live updates do not duplicate rows/signals or lose the selected valid quest. Hidden tabs do no periodic work.
- Browsing and Show on map never mutate quest state.

### Shared Map flow

- Show on map selects Map and focuses the exact `(quest_id, objective_id)` badge, including when two quest markers share a target or a quest target shares a Location anchor.
- Advancing/completing a quest changes both the Quests details and current Map markers from the same available-objective state. The Journal shows a Next row per available objective while Map may render additional targeted available objectives at the same anchors.
- Unknown/inactive targets produce no origin marker and no false successful-focus claim. The existing Map base/player/POI behavior remains unchanged.

### Manual review

Inspect a real active quest before and after several objective transitions, then a completed quest. Review text wrapping, history length, icons, focus visibility, and Show on map at actual 640×360 scale. Save and restore at safe Location boundaries to confirm progress and markers remain consistent after Continue.

## Remaining work and follow-ups

- **Manual visual/controller sign-off:** the real 640×360 mouse/keyboard/controller pass still needs a human review covering long text, icons, repeated Journal opens, scene changes, Show on map and final completion.
- **Journal parallel rows:** implemented. Every available objective is projected and rendered as its own Next row with its own map action; history remains the sole progression display.
- **Tutorial markers:** all five tutorial objectives intentionally keep an empty `map_target_id` because the quest is confined to premade Locations. Markers remain available to later quests with manifest targets.
- **Tracking:** all targeted available objectives appear on Map. If marker clutter becomes a problem, design quest tracking separately rather than overloading list selection.
- **History granularity:** completed objectives are the only history entries. Narrative-only events require a later design and must not be inferred from played cutscenes.
- **Bank Robbery continuation:** the fork/join definition, its 200-unit fund, the 500-money bank reward, the Trail expedition/Trail Return contract and multiple Next rows are implemented. Production triggers, quest Locations/cutscenes/encounters and the Trail Return screen are also implemented. B3.5a generated-Location correctness and the B3.5b shared-input Clearwater Grove expedition Locations, production expedition lifecycle, persistent herbs and Clean Cut are implemented in [Bank Robbery Implementation Plan](../Iterative/Bank%20Robbery%20Implementation%20Plan.md); the `HerbGathering` prototype is retired.
- **Persistence growth:** quest progress, the quest fund and the active Trail expedition each have a versioned save/reset snapshot (`SaveGame` format version 5). New fund, expedition or Trail Return state must extend those snapshots with validation and migration rather than bypassing `SaveGame`.
- **Reward breadth:** money plus item/resource/legendary objective rewards are implemented and covered by `TestQuests` and `TestQuestRewards`; authoring production item rewards remains content work when a canonical quest needs one.


