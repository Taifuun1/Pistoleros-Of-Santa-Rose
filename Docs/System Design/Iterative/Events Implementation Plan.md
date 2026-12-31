# Events Implementation Plan

**Status: Events 0 (characterization and regression seams), Events 1 (neutral catalog, bounded sessions and shared modal), Events 2 (held outcomes, resource changes and reward refusal), Events 3 (Shootout-count modifiers and trades), Events 4 (generated-Location events and combat return), Events 5 (production content and measured balance) and Events 6 (presentation review, integration and documentation) are implemented (2026-12-22); physical-controller acceptance remains deferred QA.** Generated-Location arrival actions were extended by WFC 5 and closed out by WFC 6 (2026-12-23) to format-3 three-action records (`none`/`event`/direct `shootout`); the unfiltered `RunAll` gate passed 121/121 tests with exit 0. This plan turns the Events backlog in [Features](../../Features.md) into an incremental, code-level delivery sequence. It preserves the useful Overworld event, encounter, Party, generated-Location and persistence foundations while replacing the current single-step, immediate-outcome popup flow.

Related documents: [System Coherence](../System%20Coherence.md), [Generated Location Polish](Generated%20Location%20Polish.md), [Content and Balance Catalog](../Content%20and%20Balance%20Catalog.md), [Testing](../Testing.md) and [Implementation Gaps](Implementation%20Gaps.md).

## 1. Scope

Deliver all of the following:

- On-Trail, semi-random Overworld events at travelled-distance intervals.
- Deterministic events when first arriving in a generated-Location chunk.
- Independent Overworld and Location pools, each with generic and canonical-Zone content.
- A modal title/description/choice popup that blocks movement and requires a choice.
- Directed event sequences of one to three player choices.
- Held outcome descriptions followed by an explicit acknowledgement button.
- Shootout, resource gain, resource loss, journey modifier, resource-for-modifier trade and flavor-only outcomes, while retaining the implemented injury, recovery, quest and scene outcome kinds.
- Atomic resource/modifier transactions and recoverable inventory-capacity failures.
- A deliberate **Leave Reward** action when a reward does not fit, allowing the player to abandon the incoming bundle instead of dropping existing items.
- Persistent Party journey modifiers lasting an authored number of completed Shootouts.
- Deterministic generated-chunk event decisions, duplicate prevention and save/Continue behavior.
- Production content, focused tests, content lint and documentation close-out.

### Non-goals

- Supplies, camping and supply-consumption mechanics. A later Supplies implementation may subscribe to settled event results.
- New Zones, quests, encounters or animal combat actors. Encounter outcomes reuse canonical Zone pools.
- General player-selected combat loot or a redesign of Shootout reward overflow.
- Saving active popup state, current event steps, pending rewards, combat nodes, pause owners or music stacks.
- A general modifier-removal UI. Resource mitigation uses authored replacement modifiers as specified below.
- Physical-controller acceptance beyond the project's existing deferred-QA policy.

## 2. Current-state findings

| Area | Current code and behavior | Required consequence |
|---|---|---|
| Overworld cadence | `Globals/OverworldEvents.gd` accumulates distance, rolls through an injected RNG and holds `event_active` until the popup closes | Keep deterministic cadence seams, but gate rolls on `Locations.isOnTrail()` and delegate active sessions to a neutral service |
| Cadence probability | `rng.randf() * 100.0 < EVENT_CHANCE_PER_TICK` with `0.15` means 0.15% per eligible movement update, not 15% | Characterize before changing balance; later use explicit distance-between-rolls and probability-per-roll knobs |
| Trail eligibility | `Actors/Overworld/PlayerOverworldActor.gd` calls `add_distance()` on all movement without an On-Trail check | Off-Trail movement must neither trigger nor bank event distance |
| Content pools | Generic plus six canonical Zone files merge through `ZONE_EVENT_FILES`; Zone lookup uses `OverworldZoneCatalog` | Preserve this mapping for Overworld and create a separate Location mapping |
| Generated chunks | `GeneratedLocationSession` owns deterministic seeds/discovery; `LocationMapBase` commits safe arrivals and emits `chunkArrived` | Build on these seams rather than adding a second random or chunk-state source |
| Popup movement | `UI/OverworldEvent/OverworldEventPopup.gd` shows the popup without acquiring pause; wagon movement continues in `_physics_process()` | Use SceneManager's shared `ModalPauseCoordinator` |
| Mandatory choice | The current Close button dismisses without resolving anything | No pre-choice Close or `ui_cancel` escape |
| Outcome presentation | `result` is a legacy id and is not presented; effects begin on the choice press | Terminal choices create a visible held result before commitment |
| Encounter outcomes | `EncounterRequest` and SceneManager provide validated launch/return | Launch only after result acknowledgement and preserve exact generated-Location origin data |
| Resource gains | `loot` applies immediately; `Party.applyLoot()` permits partial overflow and money can apply independently | Use an all-or-nothing event transaction at acknowledgement |
| Capacity recovery | Overflow is displayed as “left behind” with no Journal route | Offer Manage Inventory and Leave Reward; do not silently discard or partially pay |
| Resource losses | No event outcome consumes a resource | Add split-stack, all-or-nothing resource consumption |
| Shootout modifiers | `ShootoutEffectManager` handles fight-scoped effects and turn/round countdowns | Add Party-owned cross-fight modifier state; do not misuse turn counters |
| Multi-step events | Every event has one flat choice list | Validate and navigate a bounded directed step graph |
| Tests | `TestOverworldEvents` covers cadence and outcome dispatch; lint covers existing outcome schemas | Add popup, transaction, modifier, chunk-flow, save/restart and broken-fixture coverage |

## 3. Resolved implementation decisions

1. **One active event service.** `OverworldEvents` retains Overworld cadence and pool selection only. A new neutral `Events` autoload owns the active session shared by Overworld and generated Locations.
2. **Party owns resources and journey modifiers.** No second modifier wallet, resource ledger or member store is introduced.
3. **Selection is not commitment.** A terminal choice only constructs and presents an outcome. Continue performs the domain command or encounter launch exactly once.
4. **Rewards are all-or-nothing.** Capacity refusal changes neither inventory nor Party money and allocates no item instance ids.
5. **Leaving a reward is explicit and safe.** After an `insufficient_capacity` result, **Leave Reward** abandons the complete incoming bundle, applies no money/items/resources/modifiers/costs, and resolves the event. It never removes existing items and never means “accept what fits.”
6. **Inventory retry preserves the held outcome.** Manage Inventory temporarily hides the event presentation without ending its session. Closing the Journal restores the same outcome for another Continue attempt.
7. **Generated events are first-discovery events.** A fresh chunk plan is created only on first successful arrival. An unresolved plan may resume after interruption; a resolved or deliberately empty chunk never rerolls.
8. **A Shootout launch resolves its source event.** A rejected/failed launch leaves the event held and unresolved, so it does not reopen on the exact return.
9. **Every completed Shootout counts.** Victory, defeat, Flee and Vamoose consume one modifier count. A rejected launch, failed scene load or duplicate result consumes none.
10. **Mitigation is authored replacement.** A trade may replace a matching negative modifier with a weaker authored definition. It does not silently cleanse arbitrary modifiers.
11. **Active events are transient.** Restart reconstructs an unresolved chunk event from step one. Event outcomes have no pre-acknowledgement side effects to duplicate.
12. **No content cross-fallback.** A missing Location pool does not borrow Overworld content, and a missing Zone pool does not borrow another Zone.

## 4. Target architecture and ownership

```text
Overworld movement
  -> OverworldEvents.add_distance()
       -> On-Trail + active-modal checks
       -> deterministic cadence + canonical Zone + Overworld pool
       -> Events.start(request)

Generated Location safe first arrival
  -> LocationEventPlanner deterministic chunk plan
  -> canonical Zone from saved Overworld entrance
  -> Location generic + Zone pool
  -> Events.start(request)

Events autoload / EventSession
  -> step navigation, availability previews and RESULT_HELD
  -> acknowledgement, refusal, retry or Leave Reward

EventPopup (SceneManager-owned)
  -> renders session views only
  -> Continue / Manage Inventory / Leave Reward

EventOutcomeResolver
  -> pure validation and typed command preparation

Party.applyEventTransaction()
  -> candidate inventory/resources/money/modifier state
  -> one atomic commit or no mutation

Party.getFightData()
  -> applicable journey-stat contributions per fighter

Shootout.getModifiedStat()
  -> Rodeo value -> journey modifiers -> ordinary fight effects

SceneManager acknowledged Shootout result
  -> Party.consumeCompletedShootout() exactly once
```

| Component | Owns | Must not own or mutate |
|---|---|---|
| `OverworldEvents` | Distance cadence, Overworld Zone/pool choice, production RNG | Current steps, popup buttons, chunks or Party rewards |
| `Events` / `EventSession` | One active session, bounded steps, held result, terminal lifecycle | Persistent modifier or inventory state |
| `EventCatalog` | Surface/pool mapping and validated immutable definitions | Live session state |
| `EventOutcomeResolver` | Outcome validation, previews and typed preparation | Direct Party/Quest/Scene mutation during validation |
| `EventPopup` | Presentation, focus and user commands | Domain calculations or direct Dictionary writes |
| `Party` | Money, inventory, members, active journey modifiers and transactions | Event cadence or chunk planning |
| `LocationEventPlanner` | Pure deterministic chunk plans | Saving, rendering, rewards or WFC generation |
| `GeneratedLocationSession` | Persisted chunk-event metadata and seeds | Active popups, current steps or pending rewards |
| `SceneManager` | Event modal/pause/music, Journal hand-off, encounter routing | Event content or modifier arithmetic |

## 5. Event session state machine

```text
IDLE
  -> CHOOSING(step 1)
  -> CHOOSING(step 2)       # next_step only
  -> CHOOSING(step 3)       # next_step only; branches terminate here
  -> RESULT_HELD
  -> COMMITTING
       -> CLOSED             # committed outcome or accepted encounter launch
       -> RESULT_HELD        # readable refusal; retry remains possible
  -> CLOSED                  # Leave Reward after insufficient_capacity only
```

`COMMITTING` is synchronous for domain transactions. Input is disabled for its duration. An encounter counts as launched only when `SceneManager.launchShootout()` returns true; an asynchronous transition is not treated as complete.

### Public API

```gdscript
signal opened(view: Dictionary)
signal view_changed(view: Dictionary)
signal result_refused(view: Dictionary)
signal closed(result: Dictionary)

# request: {
#   surface: "overworld" | "location",
#   event_id: String,
#   zone_id: String,
#   source_id: String,
#   origin: Dictionary,
#   definition: Dictionary,       # Resolved/deep-copied by EventCatalog.
#   runtime_context: Dictionary, # Live session references; never saved.
#   seed: int,
# }
func start(request: Dictionary) -> Dictionary
func choose(choiceId: String) -> Dictionary
func acknowledge() -> Dictionary
func abandonReward() -> Dictionary
func getView() -> Dictionary
func isActive() -> bool
func isResultHeld() -> bool
func resetForNewGame() -> void
```

`choose()` validates the current step and choice id, navigates `next_step`, or prepares the terminal outcome. It never grants, consumes, starts a quest, changes scenes or launches combat. `acknowledge()` is valid only in `RESULT_HELD`. `abandonReward()` is valid only when the last acknowledgement returned `insufficient_capacity` for a `loot` outcome. All other calls return `invalid_state`.

### Session view contract

```gdscript
{
    "state": "choosing" | "result_held" | "committing",
    "surface": "overworld" | "location",
    "event_id": String,
    "title": String,
    "step_id": String,
    "step_number": int,             # 1-3.
    "text": String,
    "image_type": String,
    "music": String,
    "choices": [{
        "id": String,
        "label": String,
        "available": bool,
        "reason": String,
    }],
    "result_text": String,
    "outcome_summary": Array[String],
    "can_continue": bool,
    "can_manage_inventory": bool,
    "can_abandon_reward": bool,
    "refusal_reason": String,
}
```

Views are deep copies. UI code never receives the live session Dictionary or Party-owned modifier records. `can_manage_inventory` and `can_abandon_reward` become true only after an actual capacity refusal from Continue.

## 6. Event content and validation

### 6.1 Surface-specific catalogs

```text
Data/Events/
├── Overworld/
│   ├── GenericEvents.gd
│   ├── KipleyWildsEvents.gd
│   ├── CassidyHillsEvents.gd
│   ├── OakleyPeakEvents.gd
│   ├── UriePrairieEvents.gd
│   ├── TillhillMarshEvents.gd
│   └── WildWestEvents.gd
└── Locations/
    ├── GenericLocationEvents.gd
    ├── KipleyWildsLocationEvents.gd
    ├── CassidyHillsLocationEvents.gd
    ├── OakleyPeakLocationEvents.gd
    ├── UriePrairieLocationEvents.gd
    ├── TillhillMarshLocationEvents.gd
    └── WildWestLocationEvents.gd
```

`Data/Events/EventCatalog.gd` owns `surface -> { generic, zones }` paths:

```gdscript
# Results are deep copies and never fall back to another surface or Zone.
func getPool(surface: String, zoneId: String) -> Dictionary
func getEvent(surface: String, zoneId: String, eventId: String) -> Dictionary
func validateAll(zoneCatalog, itemCatalog, questCatalog, mapData) -> Array[String]
```

Use canonical snake_case event and choice ids. Display titles are presentation, not lookup keys. Existing Overworld files move under `Data/Events/Overworld/` without changing event identities.

### 6.2 Event definition and bounded steps

```gdscript
{
    "id": "abandoned_wagon",
    "title": "Abandoned Wagon",
    "weight": 2,
    "start_step": "approach",
    "steps": {
        "approach": {
            "text": "An overturned wagon sits beside the trail.",
            "image_type": "item",
            "music": "",
            "choices": [
                {
                    "id": "search",
                    "label": "Search the wreckage",
                    "next_step": "wreckage",
                },
                {
                    "id": "leave",
                    "label": "Leave it be",
                    "result_text": "You leave the wagon untouched.",
                    "outcome": { "kind": "none" },
                },
            ],
        },
        "wreckage": {
            "text": "The remaining cargo is trapped beneath a broken axle.",
            "choices": [
                {
                    "id": "salvage",
                    "label": "Dig out the supplies",
                    "result_text": "You recover a small bundle of supplies.",
                    "outcome": {
                        "kind": "loot",
                        "money": 8,
                        "items": [{
                            "kind": "item",
                            "definition_id": "paregoric",
                            "quantity": 1,
                        }],
                    },
                },
                {
                    "id": "tracks",
                    "label": "Study the tracks instead",
                    "result_text": "The trail has gone cold.",
                    "outcome": { "kind": "none" },
                },
            ],
        },
    },
}
```

`Data/Events/EventDefinitionValidator.gd` is pure and returns readable errors. Validate:

- Matching dictionary key and `id`, positive weight and valid `start_step`.
- At least two initial choices and at least one choice on every other step.
- Unique step/choice ids and known fields only.
- Exactly one of `next_step` or `outcome` per choice and nonempty terminal `result_text`.
- Resolved `next_step` references, no cycles and no unreachable steps.
- Every path reaches an outcome within three choices; step three cannot use `next_step`.
- Outcome schemas/references, music, image types and duplicate ids within a surface pool.

`Data/Events/EventLegacyAdapter.gd` temporarily converts flat `text`/`choices` content to one step. Production must use the explicit graph by Events 5; the adapter is then removed rather than retained as a second permanent authoring path.

### 6.3 Outcome schemas

Keep `none`, `text`, `encounter`, `loot`, `injury`, `recover`, `quest` and `scene`, preserving their current fields except for held-result dispatch. Add:

```gdscript
{ "kind": "resource_loss", "resources": [
    { "definition_id": "pelt", "quantity": 1 },
] }

{
    "kind": "modifier",
    "modifier_id": "steady_hands",
    "scope": "member", # member | party
    "member": "Walker Langley", # Optional; omit for a random active member.
    "shootouts": 2,
}

{
    "kind": "trade",
    "resources": [
        { "definition_id": "pelt", "quantity": 1 },
    ],
    "modifier_id": "steady_hands",
    "scope": "party",
    "shootouts": 3,
}
```

Outcome preparation returns a typed command:

```gdscript
{
    "success": true,
    "kind": String,
    "transaction": {              # Resource/modifier outcomes only.
        "money": int,
        "items": Array[Dictionary],
        "consume_resources": Array[Dictionary],
        "modifiers": Array[Dictionary],
    },
    "encounter_options": Dictionary,
    "quest_action": Dictionary,
    "scene": Dictionary,
    "injury": Dictionary,
    "summary": Array[String],
}
```

`canChoose(choice, runtimeProviders)` combines pure validation with affordability/target checks. Insufficient trade resources return `insufficient_resources`; mitigation without its matching active modifier returns `modifier_not_active`. Disabled choices expose the reason in their tooltip.

### 6.4 Modifier definitions

`Data/Events/ModifierData.gd` owns immutable definitions:

```gdscript
{
    "steady_hands": {
        "display_name": "Steady Hands",
        "description": "+1 revolver damage.",
        "replaces": "",
        "modifiers": [
            { "stat": "damage.lead.revolver", "amount": 1 },
        ],
    },
    "shaken_less": {
        "display_name": "Steadied",
        "description": "-1 High Tailin' instead of -2.",
        "replaces": "shaken",
        "modifiers": [
            { "stat": "highTailin", "amount": -1 },
        ],
    },
}
```

A Party runtime modifier instance is:

```gdscript
{
    "instance_id": "event_modifier_7",
    "definition_id": "steady_hands",
    "scope": "member",             # member | party.
    "member": "Walker Langley",   # Active resolved target; empty for party.
    "remaining_shootouts": 2,
    "source_id": "overworld:abandoned_wagon:salvage",
}
```

Rules:

- Duration is a positive integer. Every stat path/amount passes `CombatStatRegistry` integer-modifier validation.
- Party scope applies to every selected Party fighter at setup. Member scope chooses a current active Party member when the choice is selected; authoring an explicit `member` pins that target, while omitting it selects a random active member once and stores that target in the held result.
- Instances stack by summing contributions while retaining independent durations.
- Departed-member records remain saved but dormant; their duration still counts down so rejoining cannot preserve them indefinitely.
- `replaces` is empty for ordinary grants. For mitigation it names a negative definition and replaces only active instances with the same scope/member target.
- Replacement and resource consumption share one candidate Party transaction. A missing match refuses the trade before any consumption.
- Ids come from Party's persisted `_nextEventModifierNumber`; `source_id` is diagnostic, not an identity key.
- First-pass content uses flat combat stats only. No percent mechanics, persistent HP attrition, status effect or Rodeo is implied.

## 7. Atomic Party transactions

Add one canonical Party command:

```gdscript
# transaction: {
#   money: int,                            # Non-negative event reward money.
#   items: Array[Dictionary],              # Complete stackable items to grant.
#   consume_resources: Array[Dictionary],  # {definition_id: String, quantity: int > 0}.
#   modifiers: Array[Dictionary],          # Outcome data, not prepared runtime nodes.
# }
# Returns {success, reason, accepted, consumed, granted_modifiers, replaced_modifiers}.
func applyEventTransaction(transaction: Dictionary) -> Dictionary
```

Build candidate state before assignment:

1. Reject unknown fields/types and require `Locations.canGrantLoot()` for resource/modifier outcomes. `none` never calls this command.
2. Resolve item definitions and build stackables without allocating live instance ids.
3. Validate modifier definitions, targets, durations and mitigation matches against current Party state.
4. Aggregate costs by `definition_id`, verify availability across split stacks, and remove them only from `candidateInventory`.
5. Call `InventoryRules.planAdd()` for all gains against `candidateInventory` and `candidateNextInstanceNumber`. Any overflow returns `insufficient_capacity`.
6. Create `candidateModifiers` by applying replacements and appending instances using `candidateNextEventModifierNumber`.
7. Assign inventory, money, both counters and modifiers together.
8. Emit `inventoryChanged`, `moneyChanged` and `partyChanged("")` once each only for affected state, after assignment.

Failure returns stable reasons including `off_trail`, `data_unavailable`, `management_unavailable`, `invalid_transaction`, `invalid_item`, `invalid_modifier`, `unknown_member`, `modifier_not_active`, `insufficient_resources` and `insufficient_capacity`. No candidate, signal or partial result escapes on failure.

### Leave Reward transaction boundary

Only a `loot` outcome may end through **Leave Reward**. `Events.abandonReward()`:

1. Requires the previous `acknowledge()` to have returned `insufficient_capacity`.
2. Revalidates that the held outcome is the same `loot` result.
3. Calls no Party or modifier mutation method.
4. Returns `{success: true, reason: "", resolution: "reward_abandoned"}`.
5. Marks a Location chunk resolved, releases the Overworld event lock, closes the popup and balances pause/music exactly once.

A later Continue clears the refusal after a successful commit. Inventory changes caused by unrelated/debug state do not silently replace the held reward. There is no partial acceptance path. If future content adds unique/legendary event rewards, that content needs a separately reviewed abandonment confirmation rather than silently reusing generic loot behavior.

## 8. Popup, modal and inventory-management flow

Move the generic presentation to `UI/Event/EventPopup.tscn` and `EventPopup.gd`, instanced directly under SceneManager's new `EventLayer` (layer 7, above Vendor and below Flair/Debug/Transition). Remove the Overworld-scene popup after all callers migrate.

### Authored scene structure

```text
EventLayer (CanvasLayer 7)
└── EventPopup (CenterContainer, PROCESS_MODE_ALWAYS, hidden)
    └── PanelContainer/VBoxContainer
        ├── HeaderMargin/Header                   # RichTextLabelExtended
        ├── ContentMargin/ContentScroll/ContentVBox
        │   ├── EventImage                       # RichTextLabelExtended
        │   ├── Description                      # Label, word wrapped
        │   ├── Separator
        │   └── ChoiceList                       # VBoxContainer
        ├── ResultSummary                        # Label, word wrapped
        ├── RefusalText                          # Label, word wrapped
        └── ActionRow
            ├── ContinueButton
            ├── ManageInventoryButton
            └── LeaveRewardButton
```

Static nodes are authored in the scene. Choices instantiate `UI/Event/EventChoiceButton.tscn`; do not create ad-hoc Labels/Buttons for each result state. Focus moves to the first available choice, then Continue after a terminal choice. There is no pre-choice Close button and `ui_cancel` does not dismiss. Result acknowledgement uses Continue, not a hidden cancel shortcut.

SceneManager injects its existing `_pauseCoordinator` and MusicPlayer interface. Opening acquires pause once and pushes music once by session id. Re-rendering steps does not push again. Closing through a committed outcome, abandoned reward, New Game, or a deliberate scene hand-off releases each exactly once.

### Inventory-management APIs

```gdscript
# Allowed only for an event in RESULT_HELD after insufficient_capacity.
func openEventInventory() -> bool
func closeEventInventory() -> void
func isEventOpen() -> bool
```

`openEventInventory()`:

1. Verifies the held capacity refusal and that no transition/vendor/debug modal is active.
2. Hides `EventPopup` without ending `Events` or releasing its event/music identity.
3. Opens the Journal directly on Inventory with a marker that the return owner is the held event.
4. Uses the shared pause coordinator; it does not directly toggle `get_tree().paused` or fake closing the event.

`closeEventInventory()` closes Inventory, clears the return marker and shows the same held result with its refusal and both recovery actions. Ordinary Journal hotkeys cannot bypass the event for unrelated navigation. Party management remains subject to `inventoryManagementAllowed`, and all drop/equip commands remain Party-owned.

On a subsequent capacity failure the popup stays open with an updated warning. On success, both recovery buttons are disabled before close. **Leave Reward** requires no further item deletion and enables a player who does not want to drop anything to finish the event safely.

## 9. Shootout modifier integration

### Party projection and combat read

`Party` adds:

```gdscript
var _eventModifiers: Array[Dictionary] = []
var _nextEventModifierNumber := 1

func getEventModifierSnapshot() -> Array[Dictionary]
func consumeCompletedShootout() -> Dictionary
```

`Party.getFightData()` calls a pure `Shootout/EventModifierProjector.gd` helper with the member key and a deep-copied modifier array. Returned fight data adds `eventStatModifiers: Array[Dictionary]` without changing base stats.

`Shootout.getModifiedStat(actor, statPath, baseValue)` retains this order:

1. Actor's Rodeo-modified value.
2. Sum matching `eventStatModifiers` through the pure projector.
3. `ShootoutEffectManager.getStatModifier()` for ordinary per-fight effects.

Journey modifiers never enter `ShootoutEffectManager.effects`, receive no `turnsLeft`/`roundsLeft`, and are not treated as bleed/poison/taunt effects.

`SceneManager._on_shootout_ended()` calls `Party.consumeCompletedShootout()` after its existing `handled` guard and before origin routing. The Party method decrements every active instance, removes zero entries, emits `partyChanged("")` once when changed, and returns `{success: true, consumed: int, expired: Array[String]}`. A repeated result is stopped by SceneManager. Failed loads/rejected requests never call it.

### Encounter source and generated origin

`EncounterRequest.SOURCES` gains `location_event`. Move `Overworld/OverworldEventOutcomeResolver.gd` to neutral `Events/EventOutcomeResolver.gd` during migration and build `overworld_event` or `location_event` from the session surface. `sourceId` is the stable event source plus terminal choice id.

Generated-Location encounters extend origin capture through:

```gdscript
# Returns live WFC hand-off fields; values are context data, never save nodes.
func getShootoutOriginContext() -> Dictionary
```

The map returns `definitionId`, `inputSetId`, `generatedSessionId`, `scenePath`, `currentChunk` and the exact player position. `_restoreShootoutOrigin()` forwards these fields so expedition Locations return through their shared descriptor scene and exact chunk rather than guessing a path from the runtime Location id.

## 10. Overworld cadence integration

`OverworldEvents` keeps its autoload name through migration, with this responsibility:

```gdscript
func add_distance(deltaDistance: float) -> void
func get_event_pool_for_zone(zoneId: String) -> Dictionary
func get_zone_for_chunk(chunk: Vector2i) -> String
func resetForNewGame() -> void
```

`add_distance()` rejects zero/negative/non-finite deltas and then:

1. Returns without accumulating while `!Locations.isOnTrail()`.
2. Returns while `Events.isActive()`, SceneManager is transitioning, or a blocking modal is active.
3. Accumulates actual travelled distance and uses only its local/injected RNG.
4. Selects from the current canonical Zone's Overworld generic + Zone pool, sorting stable event ids before a weighted draw.
5. Calls `Events.start()` and resets distance only when a valid event opens.

`event_active` remains a compatibility projection of `Events.isActive()` during migration, not another writable lock. `on_event_closed()` becomes a temporary delegator until its callers are removed. Catalogue/start validation failure does not install a lock.

Events 0 characterizes existing cadence without changing its feel. Events 5 replaces frame-dependent probability with authored initial balance knobs:

```gdscript
const MINIMUM_DISTANCE_BEFORE_ROLLS := 1200.0
const DISTANCE_BETWEEN_ROLLS := 600.0
const EVENT_CHANCE_PER_ROLL := 0.15
```

The scheduler permits at most one roll per completed `DISTANCE_BETWEEN_ROLLS` after the minimum. It never catches up Off-Trail distance and uses no global `randf()`/`randomize()` after initialization. Tests sample seeded distributions and bounds rather than treating placeholder balance values as invariants.

## 11. Generated-Location event integration

### 11.1 Pure planning

Each generated definition may author:

```gdscript
"events": {
    "chance": 35,
    "shootoutChance": 25,
}
```

Missing `events` means disabled. `chance` is the percent of first-discovery chunks offering any event; `shootoutChance` is the percent of those offered chunks permitting encounter-bearing events. Both are integer percentages in 0-100 and remain balance data. The session's entry chunk is always event-free: `LocationEventPlanner.plan()` returns an empty no-event plan there and `LocationMapBase` neither records nor offers an entry-chunk event.

`Location/Location Generation/LocationEventPlanner.gd` is pure:

```gdscript
# rules: validated generationVariables.events Dictionary.
# pool: merged Location generic + canonical Zone Dictionary.
# Returns {event_id: String, allows_shootout: bool}; empty id means no event.
static func plan(session, chunk: Vector2i, rules: Dictionary, pool: Dictionary, zoneId: String) -> Dictionary
```

Use `session.rngFor("location-event-v1", chunk)`, never global RNG. Filter the pool by `allows_shootout`; an eligible chunk may still select a noncombat event. Precompute `contains_encounter` by walking every terminal choice in each definition. A Shootout-eligible plan without a legal encounter event is a content error, not a flavor-event fallback. Sort candidate ids before weighted selection.

Resolve Zone from `Overworld.spawnChunk`, the saved entrance anchor, through `OverworldZoneCatalog.zoneForChunk()`. Expedition descriptors and static entries both retain this anchor. Do not add private chunk bands to the planner or generation definitions. Direct tests inject a Zone; a direct run without a trustworthy anchor returns `zone_unavailable` rather than silently choosing a default.

### 11.2 Persisted chunk event state

Advance `GeneratedLocationSession.FORMAT_VERSION` from 1 to 2:

```gdscript
# Vector2i chunk -> {
#   event_id: String,        # Empty means deliberately no event.
#   allows_shootout: bool,
#   resolved: bool,
# }
var chunkEventStates: Dictionary = {}

func getChunkEventState(chunk: Vector2i) -> Dictionary
func setChunkEventState(chunk: Vector2i, state: Dictionary) -> Dictionary
func markChunkEventResolved(chunk: Vector2i, eventId: String) -> bool
```

Export cell-keyed, deterministically ordered records containing only those three data fields. Validate chunks belong to `layoutChunks`, ids are Strings, flags are booleans, and empty plans have `allows_shootout == false` and `resolved == true`. Version-1 imports migrate to an empty map; malformed imports change nothing.

`setChunkEventState()` is the only plan writer and refuses to overwrite an existing record. `markChunkEventResolved()` requires a matching pending event id and returns true only for its first transition. Static sessions remain owned by `GeneratedLocations`; expedition sessions remain exclusively owned by `TrailExpedition`. SaveGame audits both through those owners.

### 11.3 Arrival orchestration

`LocationMapBase` records whether `_commitCurrentChunk()` inserted the current chunk into discovery. Do not open directly from `session.chunkDiscovered`: that signal occurs before the transition settles.

Initial display offers an event only after `_resumeReady == true`, sensors have settled and state is `ACTIVE`. Border crossings offer only after `_commitArrival()` has restored player control and state is `ACTIVE`.

```gdscript
# firstDiscovery is true only when this arrival inserted the chunk into discovery.
func _offerLocationEvent(firstDiscovery: bool) -> void
func canOfferLocationEvent() -> bool
func isLocationEventOpen() -> bool
```

`canOfferLocationEvent()` requires On Trail, a valid owned session/current chunk, no harvest overlay, no open overview/Journal/vendor/debug/event, no transition, and a resolvable Location pool. The offer algorithm is:

1. If `currentChunk == session.entryChunk`, return without recording or offering an event.
2. Read `chunkEventStates[currentChunk]`.
3. If resolved or deliberately empty, return.
4. If pending and this is not first discovery, reload the recorded event id and Shootout flag without rerolling.
5. If no record and `firstDiscovery == false`, return.
6. Otherwise call `LocationEventPlanner.plan()` once and persist its record before starting UI. A no-event record is immediately resolved.
7. Start `Events` with `surface: "location"`, canonical Zone, definition and runtime session/chunk context. `source_id` is `<location>:<chunk>:<event>:<choice>`.

The popup pauses the tree and prevents border sensors/interactions. `requestChunkCrossing()`, `canOpenOverview()`, harvest activation and `blocksJournal()` also consult the active Location event so programmatic calls cannot bypass the modal. The §8 inventory flow is the only nested-UI exception.

Resolution callbacks are scoped to `runtime_context` identity:

- Non-encounter success or Leave Reward calls `session.markChunkEventResolved(currentChunk, eventId)`.
- Encounter success marks resolved only after `SceneManager.launchShootout()` accepts.
- Failure, cancelled load and capacity refusal leave the plan pending.
- A callback whose session instance id, chunk or event id no longer matches the active map is ignored as stale.

A Shootout return finds the chunk resolved and does not reopen it. Restarting a pending record reconstructs step one after initial readiness; no reward, cost or current-step state is restored.

## 12. Persistence, reset and failure contracts

### 12.1 Party/save migration

Party moves from state version 3 to 4:

```gdscript
{
    "eventModifiers": Array[Dictionary],
    "nextEventModifierNumber": int >= 1,
}
```

Global save format moves from 9 to 10. `SaveGame.MIGRATION_STEPS[9] = "migrateEventModifiers"` reads only the migrating payload, adds an empty modifier list and counter 1, sets Party state to 4, and returns the complete payload at top-level version 10.

Audit unique/nonempty instance ids, known definitions/stats, positive integer remaining counts, valid scopes, and member targets in current or archived Party members. Require the counter to be above every parsed event modifier number. Reject nodes, Callables, pending outcomes, current choices and encounter requests.

No separate modifier service is added to `NewGameCoordinator`: Party's baseline/reset clears its array and restores the counter. Register `Events` only to clear transient session/cadence state, with Party reset before Locations/Events.

### 12.2 Exactly-once and failure matrix

| Operation | Safe behavior |
|---|---|
| Double-click a choice | Only the first current-step id is accepted; later input is stale |
| Double-click Continue | `RESULT_HELD -> COMMITTING` admits one call; the second returns `invalid_state` |
| Capacity refusal | No Party fields/signals/counters change; held result and plan remain pending |
| Manage Inventory | Session/result remains; no commit or event unlock occurs |
| Leave Reward | No Party mutation; event/chunk resolves once as `reward_abandoned` |
| Trade missing resources/match | Choice is unavailable or commit refuses atomically |
| Encounter launch rejected/fails | Result stays available, chunk pending and modifier duration unchanged |
| Duplicate Shootout result | SceneManager `handled` prevents another countdown or completion |
| Scene hand-off | UI closes exactly once; no hidden outcome can fire later |
| New Game | Session, pending reward, modifiers, counters, cadence and chunk plans reset by their owners |
| Malformed save | Full payload is rejected before domain commit, preserving the previous session |

Stable public result shape:

```gdscript
{
    "success": bool,
    "reason": String,
    "resolution": "none" | "committed" | "encounter_launched" |
                  "reward_abandoned" | "invalid_state",
    "kind": String,
    "source_id": String,
}
```

No caller uses `bool(resultDictionary)` as success. Quest and scene commands are consumed through their declared return types (`bool` or `result.success`), never through generic Dictionary truthiness.

## 13. Content validation

Extend `Tests/TestContentLint.gd` with the runtime's pure validators and broken fixtures:

- Surface/Zone catalog keys, existing files and canonical Zone ids.
- Unique nonempty ids, positive weights, titles, valid images/music, and no generic/Zone shadowing within a surface.
- Graph reachability, unique choices, valid references, cycle rejection, maximum depth three and terminal result text.
- Outcome fields, item/resource kinds/quantities, modifier definitions/targets/durations/stats, and valid mitigation replacements.
- Encounter paths/pools, quest/scene references, and Location event percentages in 0-100.
- Save-state audits reject unknown fields and transient objects.
- Separate production fixtures cannot leak events between surfaces or Zones.

Runtime uses the same preparation errors and fails closed. Validation warnings must not turn malformed production content into a flavor event.

## 14. Iterative implementation phases

Each phase lands code, focused tests and relevant documentation together. A phase is complete only when its exit gate passes; this plan never marks a future implementation complete merely because its contract is written.

### Events 0 — Characterization and regression seams

**Status: implemented (2026-12-22).** Production event code and content are unchanged. Before the additions, `TestOverworldEvents`, `TestEncounterFlow`, `TestGeneratedLocationFlow`, `TestExpeditionLocations`, `TestSaveGame` and `TestSaveRestart` each passed with exit code 0.

- `TestOverworldEvents` now pins the current `0.15` constant and percentage-scaled comparison, observes seed 4242 triggering at tick 78 both Off and On Trail, and verifies that each existing Overworld pool merges only generic plus its own Zone content while no Location event API exists.
- `TestEventCharacterization.tscn` originally drove the pre-Events-1 popup; Events 1 intentionally replaces that baseline coverage with `TestEventPopup.tscn` and leaves this scene responsible for the generated-origin characterization below.

These assertions characterize the immediate behavior that Events 1, 2 and 4 intentionally replace; they are baseline history, not current acceptance criteria after their replacing phase lands.

1. ✅ Run the existing Overworld event, encounter, generated-Location and save suites to establish the baseline.
2. ✅ Extend characterization for current cadence, pool isolation, the current immediate-loot behavior, and the real popup's movement/close behavior.
3. ✅ Pin the exact generated-origin context currently available and characterize the missing descriptor/scene-context cases before adding Location encounter launches.
4. ✅ Record the actual cadence comparison (`0.15%` per eligible movement update) and leave balance unchanged in this phase.

**Proof:** `TestOverworldEvents` and `TestEventCharacterization.tscn`, plus baseline runs of `TestEncounterFlow`, `TestGeneratedLocationFlow`, `TestExpeditionLocations`, `TestSaveGame` and `TestSaveRestart`.

**Exit gate:** met — the baseline is recorded, and the new integration assertions distinguish current behavior from the target held-result and full-origin contracts.

### Events 1 — Neutral catalog, bounded sessions and shared modal

**Status: implemented (2026-12-22).**

- `Data/Events/Overworld/` now owns all existing Overworld files, and Events 4–5 later authored the separate Location pools, converted every file to canonical explicit steps and removed the temporary `EventLegacyAdapter`.
- `EventDefinitionValidator` validates one-to-three-choice directed graphs, ids, required fields, terminal text, outcomes and references. `Events/EventSession` owns one transient session: navigation only advances steps; a terminal choice prepares a readable held result; Continue invokes dispatch once; refusal remains held and retryable.
- `OverworldEvents` is restricted to On-Trail travelled-distance cadence and neutral catalog selection; active state and dispatch belong to `Events`. The Events 0 immediate Off-Trail behavior and exact pool-characterization assertions were intentionally replaced. Cadence probability remains unretuned.
- `UI/Event/EventPopup` under SceneManager's layer-7 EventLayer renders authored title/image/description/choices, removes the Close escape, blocks `ui_cancel` and Journal, acquires shared modal pause, balances music and shows held outcome descriptions. At the Events 1 close no Inventory-retry, Leave Reward, modifier or Location-event action was exposed; Events 2 adds capacity-only Inventory retry and Leave Reward.
- Every existing outcome kind dispatches at Continue through `Events/EventOutcomeResolver`: `none`/`text`, `encounter`, `loot`, `injury`, `recover`, `quest` and `scene`. At the Events 1 close event `loot` still used the legacy capacity-aware `applyLoot` path at acknowledgement; Events 2 replaces event loot with atomic Party transactions and adds `resource_loss`.
- Observed validation: `TestEventCatalog`, `TestEventSession`, `TestEventPopup`, `TestEventCharacterization` and `TestOverworldEvents` passed in the Event-filtered runner; `TestContentLint`, `TestEncounterFlow`, `TestGeneratedLocationFlow`, `TestNewGameReset` and `TestSaveRestart` also passed.

**New/expanded proof:** `TestEventCatalog`, `TestEventSession`, `TestEventPopup`, `TestEventCharacterization`, `TestOverworldEvents`, `TestContentLint`, `TestEncounterFlow`, `TestGeneratedLocationFlow`, `TestNewGameReset` and `TestSaveRestart`.

**Exit gate:** met for Events 1 — one-, two- and three-step events work; invalid graphs/depth/cycles are rejected at start or validation; movement and Journal access are blocked; no Close/cancel bypass exists; repeated input cannot resolve twice; terminal descriptions are visible before effects; every existing outcome kind still dispatches once; existing encounter, generated-Location, reset and restart suites remain green.

### Events 2 — Held outcomes, resource changes and reward refusal

**Status: implemented (2026-12-22).**

- `Party.applyEventTransaction(transaction)` is the single atomic event-outcome command. It validates the four-field shape, inventory availability and management policy, Trail gating, non-negative money, resource inputs and candidate inventory before assignment. Costs are aggregated across split stacks and removed from the candidate first; `InventoryRules.planAdd()` validates all gains and capacity against that candidate with a candidate instance counter. Assignment, affected signals and the result happen only after the whole candidate succeeds; modifiers remain empty until Events 3 and nonempty entries return `invalid_modifier`. Failure reasons cover `off_trail`, `data_unavailable`, `management_unavailable`, `invalid_transaction`, `invalid_modifier`, `insufficient_resources` and `insufficient_capacity`, with no partial acceptance.
- `EventOutcomeResolver.prepare()` now returns the validated outcome plus its typed party transaction for `loot` and `resource_loss`; `Events.validate_choice()` uses preparation so resource losses preview affordability and become unavailable on insufficient stock. `Events.commit_outcome()` commits prepared event loot/resource losses through `Party.applyEventTransaction()` exactly once at Continue. `loot` no longer calls `applyLoot()` for event outcomes; `resource_loss` uses the schema `{ kind: "resource_loss", resources: [{ definition_id, quantity }] }` and rejects empty, non-resource, unknown or non-positive entries. The direct compatibility dispatch path also uses the atomic transaction.
- Held `loot` remains side-effect free until Continue. On `insufficient_capacity`, `EventSession` keeps the same result, exposes `can_manage_inventory` and `can_abandon_reward` only after that refusal, and reports a full-inventory warning. `Events.abandonReward()` returns `reward_abandoned`, performs no Party/modifier mutation and closes once; non-capacity refusals and unrefused results reject abandonment. Successful Continue clears the refusal through closure.
- `EventPopup` shows the authored Manage Inventory and Leave Reward actions only after capacity refusal. `SceneManager.openEventInventory()` verifies the held refusal, transition and modal gates, suspends the popup without ending the session, sets the return marker and opens the Journal directly on Inventory; the shared pause coordinator and event music identity stay balanced. Journal dismissal/`closeEventInventory()` restores the same held view for another Continue attempt. `TOGGLE_JOURNAL` may close that Inventory return but cannot open unrelated tabs while the event is active.
- Active sessions, prepared transactions and capacity-refusal markers stay transient and outside all save domains. Existing `applyLoot()` remains for non-event sources.

**New/expanded proof:** `TestEventOutcomes` (new) covers fitting atomic loot, money-only rewards, capacity refusal with no money/signals/id changes, Off-Trail and management refusal, split-stack resource loss, insufficient stock, combined cost/gain candidate planning and malformed transactions; `TestEventPopup` covers resource-loss preview/commit, capacity refusal, real Journal drop plus manage/retry, Leave Reward with exact state preservation and balanced music; `TestEventSession` covers refusal flags and abandonment boundaries; `TestOverworldEvents` covers atomic loot refusal; `TestContentLint` adds valid and broken `resource_loss` fixtures. Observed: the Event-filtered sessions, `TestContentLint`, `TestOverworldEvents`, `TestNewGameReset`, `TestInventory` and `TestJournal` passed.

**Exit gate:** met — resource gain/loss is atomic; no reward applies before acknowledgement; a full inventory neither drops existing items nor discards/pays any part of the incoming bundle; Leave Reward resolves without a Party mutation.

### Events 3 — Shootout-count modifiers and trades

**Status: implemented (2026-12-22).**

- `Data/Events/ModifierData.gd` owns immutable `steady_hands`, `shaken` and mitigation `shaken_less` definitions with CombatStatRegistry-validated flat stat entries and explicit `replaces`. `EventOutcomeResolver` validates/prepares `modifier` and `trade` outcomes (`modifier_id`, `scope`, optional `member`, positive `shootouts`, trade `resources`), previews affordability and active replacement (`insufficient_resources` / `modifier_not_active`), and records the diagnostic `source_id`. Omitting `member` for member scope previews availability without choosing a target, then selects a random active Party member once when the terminal choice is held; explicit `member` pins and validates a current recruited target. Random member mitigation selects among active members carrying the matching negative modifier. `Party.applyEventTransaction()` validates modifiers into a candidate list, stacks ordinary grants, replaces only matching definition/scope/member instances, allocates `event_modifier_N` ids from the persisted counter, spends resources and grants modifiers atomically, and emits one `partyChanged("")` only on success. Unknown definitions, members or malformed descriptors fail closed.
- Party owns `_eventModifiers` and `_nextEventModifierNumber`, exposes `getEventModifierSnapshot()`, and adds `eventStatModifiers` to `getFightData()` through pure `Shootout/EventModifierProjector.gd` without mutating base stats. `BaseActor` carries the projected entries; `Shootout.getModifiedStat()` applies Rodeo, then journey modifiers, then ordinary `ShootoutEffectManager` effects, keeping modifiers outside per-fight effects. Party-scope entries project to each spawning Party fighter; member-scope entries only to that member.
- `Party.consumeCompletedShootout()` decrements every saved instance (including archived departed members), expires zero entries, emits one `partyChanged("")`, and returns `{success, consumed, expired}`. `SceneManager._on_shootout_ended()` invokes it after the existing one-shot `handled` guard and only for completed `victory`, `defeat`, `fled` or `vamoose` results; rejected/failed launches and duplicate results never consume. Encounter requests now accept `location_event`, and Event encounters select `overworld_event`/`location_event` from the session surface with source id `source:choice_id` when a session source exists.
- Party state format is 4 and save format is 10. `SaveGame.MIGRATION_STEPS[9] = "migrateEventModifiers"` adds canonical empty modifiers/counter 1 to format-9 Party state. Import and SaveGame audit enforce unique `event_modifier_N` ids, known definitions, positive integer durations, valid scopes/member targets across current or archived members, and a counter above every parsed instance; unknown keys or malformed values fail atomically before commit. Party reset clears modifiers and restores counter 1; no separate modifier service is registered.
- `Events/EventSession` summarizes modifier/trade held results and commits prepared transactions at Continue through the shared Events atomic path. Production content authoring and balance retuning remain Events 5.

**New/expanded proof:** `TestJourneyModifiers` (new) covers definitions, schemas, held preparation/commit with source ids, member/Party stacking, atomic resource trades, scope-isolated mitigation, failure without partial cost/grant, projection and Rodeo→journey→effect order, completed-Shootout countdown, archived-member dormancy/rejoin, and location-event source/source-id construction; `TestShootoutSceneFlow` covers real actor projection and one-count consumption on victory, Flee and Vamoose with duplicate protection; `TestSaveGame` covers format-9→10 migration, round trip and malformed modifier audits; `TestSaveRestart`/`SaveRestartVerify` prove fresh-process modifier/counter restoration, archived dormancy and combat projection; `TestNewGameReset` proves reset; `TestEncounterFlow` validates `location_event`; `TestContentLint` validates modifier definitions/outcomes and broken fixtures. Observed: `TestJourneyModifiers`, `TestShootoutSceneFlow`, `TestSaveGame`, `TestSaveRestart`, `TestNewGameReset`, `TestContentLint`, `TestEventPopup`, `TestEventOutcomes`, `TestEventCatalog`, `TestEffects`, `TestPartyLineup` and `TestEncounterFlow` passed.

**Exit gate:** met — modifiers affect real combat stats, persist exactly, expire after the authored number of completed Shootouts, never tick on failed launch/duplicate results, and trades cannot consume without granting.

### Events 4 — Generated-Location events and combat return

**Status: implemented (2026-12-22).**

- `LocationEventPlanner` validates integer `events.chance` / `events.shootoutChance` (0–100, missing disabled), resolves the canonical Zone, uses `session.rngFor("location-event-v1", chunk)`, leaves the session entry chunk event-free, filters encounter-bearing events when Shootouts are not allowed, keeps noncombat choices eligible on Shootout-capable chunks, and treats missing encounter candidates or empty pools as content errors.
- Generated-Location generic and all six Zone-specific Location event files author independent content; Clearwater Grove, Donnafolk Cave, West Field Mines and the shared Bank Robbery `ClearwaterGroveExpedition` definition declare valid event rules (Clearwater Grove and inherited ClearwaterGroveExpedition use `50/25/0`; the Clearwater Grove expedition definition inherits `herb_gatherer_cache`, `fragrant_bloom` and `briar_tangle`).
- `GeneratedLocationSession` format 3 persists deterministic cell-keyed `{arrival_action, event_id, allows_shootout, resolved}` records through append-only `setChunkEventState()` and one-time `markChunkArrivalResolved()`/`markChunkEventResolved()`. Format-2 records migrate without changing outcomes (nonempty event id → `event`; resolved empty id → `none`) and format-1 snapshots migrate to an empty map; malformed records fail all-or-nothing import; static and expedition owners both validate and persist the state. Format 3 adds the distinct direct `shootout` action, which launches through `LocationEncounterRequestBuilder`/`EncounterRequest` source `location_chunk` without an Event popup and resolves only on accepted launch; rejected requests stay pending and restore control.
- `LocationMapBase` offers events only On Trail after settled readiness, on first discovery or when resuming a pending record, and never in the session entry chunk. Active Location events block border crossings, overview, harvest activation and Journal programmatically; failure, cancellation and capacity refusal leave the plan pending; successful noncombat, Leave Reward and accepted Shootout launches resolve it once.
- `getShootoutOriginContext()` carries generation identity, owned session id, shared scene path, exact chunk/player position and the expedition descriptor. `SceneManager` captures and restores that complete generated origin, so static and expedition Shootouts return to the exact Location chunk position and resolved chunks never reopen.
- `LocationEventPlanner` covers rule boundaries including optional `directShootoutChance`, deterministic sorted selection, all three actions, capability filtering, Zone guards and production content; `TestLocationEventFlow` covers direct static/expedition Shootout launch and return, rejected-launch recovery, pending Continue, modal guards and no-repeat revisits; generated session/flow/expedition/save/content-lint suites cover format 3, format-2/1 migration and broken fixtures.

1. Add per-definition event knobs, `LocationEventPlanner`, Location pools and deterministic candidate filtering.
2. Add GeneratedLocationSession format 3 (originally format 2) and persisted chunk arrival plans/resolution. Extend its static and expedition audit/migration tests.
3. Trigger after first successful safe arrival on non-entry chunks, with modal guards coordinated against harvest, overview, Journal, border crossings and interactions.
4. Complete generated-origin context restoration and Location request producers for `location_event`.
5. Prove no-event, non-Shootout and Shootout-capable plans under injected seeds; only first discovery creates a new plan, while a pending plan restarts safely.

**New/expanded proof:** `TestLocationEventPlanner`, `TestLocationEventFlow`, `TestGeneratedLocationSession`, `TestGeneratedLocationFlow`, `TestExpeditionLocations`, `TestEncounterFlow`, `TestSaveGame` and `TestSaveRestart`.

**Exit gate:** revisits never repeat resolved events; `Continue` preserves chunk decisions; pending events restart from step one; Shootouts return to the exact static/expedition chunk and player position.

### Events 5 — Production content and measured balance

**Status: implemented (2026-12-22).**

- Every Overworld and Location event now authors stable snake_case ids, explicit `steps`, choice ids and terminal `result_text`; `Data/Events/EventLegacyAdapter.gd` and the flat result-only path are removed. `EventCatalog` loads and validates canonical definitions directly.
- Production Location content includes independent generic and Zone-specific events for every canonical Zone. Overworld and Location pools both include canonical-pool Shootout choices; `injured_medicine_wagon` is a three-step event; `prospectors_cache` Location loot and `sinkhole_trail` cover resource gain/loss; `steady_hands`/`shaken` cover positive and negative member/Party modifiers; the medicine-wagon trades cover positive trade and `shaken_less` mitigation; and the generic Location pool includes the Clearwater Grove expedition events `herb_gatherer_cache` (loot), `fragrant_bloom` (random-member modifier) and `briar_tangle` (injury/flavor). The shared `ClearwaterGroveExpedition` definition inherits Clearwater Grove's event rules at `50/25/0`.
- `OverworldEvents` uses `MINIMUM_DISTANCE_BEFORE_ROLLS = 1200.0`, `DISTANCE_BETWEEN_ROLLS = 600.0` and `EVENT_CHANCE_PER_ROLL = 0.15`. Rolls occur only at completed distance intervals after the minimum, one per interval, reset only after a valid event opens, never accumulate Off Trail and use only the local seeded RNG.
- `TestEventCatalog`, `TestOverworldEvents`, `TestLocationEventPlanner`, `TestLocationEventFlow` and `TestContentLint` cover canonical production graphs, every representative outcome profile, real production Location loot, cadence boundaries/intervals and seeded sampling; `TestEncounterFlow` exercises canonical production encounter content.

1. Convert every Overworld event to stable ids and explicit steps, then remove the legacy adapter/result-only content path.
2. Author independent generic Location events and at least one Zone-specific Location event for each canonical Zone.
3. Include production representatives for a three-step event, Overworld/Location Shootouts, resource gain/loss, member/Party positive/negative modifiers, positive trade, mitigation and flavor-only outcomes.
4. Reuse canonical encounter pools; do not invent animal combat actors for bear/alligator prose.
5. Implement distance-between-rolls cadence and tune it plus chunk chances using seeded sampling. Do not assert static starting currencies or balance values as correctness proof.

**New/expanded proof:** production graph/outcome coverage in `TestEventCatalog`, `TestOverworldEvents`, `TestLocationEventPlanner`, `TestLocationEventFlow` and `TestContentLint`.

**Exit gate:** every authored event is reachable in its intended surface/Zone, every choice resolves to a working result, no legacy result-only schema remains, and representative real-scene flows pass.

### Events 6 — Presentation review, integration and documentation

**Status: implemented (2026-12-22).**

- `TestEventPopup` validates 640×360 popup layouts for long wrapped descriptions with vertical scrolling through three choices, modifier result summaries, capacity refusal and all three result actions, including containment, ordering and non-overlap.
- Real keyboard/mouse input-pipeline coverage in `TestEventPopup` verifies focus on the first enabled choice, `ui_accept` selection, focus handoff to Continue and acknowledgement, mouse selection/acknowledgement, Inventory opening, `ui_cancel` return, slot-freeing retry and mouse Leave Reward preservation. `TestLocationEventFlow` drives generated-Location flavor, production loot and combat flows with real popup input; `TestEncounterFlow` drives a production Overworld event popup through Shootout and exact-origin return with a real mouse click and verifies the returned scene does not immediately open another event, backed by first-frame and large-jump Overworld distance filtering in `PlayerOverworldActor`. The registered debug-only `VerticalSliceQA` autoload exposes `Ctrl+Shift+I` for a full inventory, `Ctrl+Shift+L` for a forced loot event and `Ctrl+Shift+D` for a generated Location with guaranteed event rules so the remaining manual checks are reproducible; its shortcuts stay inert outside debug builds. Physical-controller acceptance remains deferred QA.
- Features now indexes the Events implementation instead of duplicating its backlog. System Coherence, Generated Location Polish, Content and Balance Catalog, Testing, Implementation Gaps and Next Steps record the landed session/content/cadence/layout/return behavior and test evidence.
- **Validation:** the affected suites, content lint and the unfiltered `RunAll` merge gate passed all 119 tests with exit 0 (2026-12-22). The follow-up herb-location event rules and QA-autoload change passed `TestEventCatalog`, `TestLocationEventPlanner`, `TestContentLint`, `TestResourceEconomy` and `TestExpeditionLocations`; the full suite was not rerun on owner request.

1. Complete automated 640×360 layout checks for long descriptions, three choices, modifier summaries, capacity refusal, and the three result actions (Continue, Manage Inventory, Leave Reward).
2. Perform the real mouse/keyboard pass for popup focus, held results, Inventory retry/abandonment, Overworld encounter return and generated-chunk return. Physical-controller acceptance follows the existing deferred-QA policy.
3. Update [Features](../../Features.md) only after acceptance: replace the detailed Events backlog with this document's index entry.
4. Update [System Coherence](../System%20Coherence.md) with neutral sessions, held results, atomic commands and modifier expiry; update [Generated Location Polish](Generated%20Location%20Polish.md) with chunk-event sequencing/state.
5. Update the [Content and Balance Catalog](../Content%20and%20Balance%20Catalog.md), [Testing](../Testing.md), [Implementation Gaps](Implementation%20Gaps.md) and [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md) with actual evidence and no early completion claims.
6. Run affected quest/encounter/expedition suites, content lint and the final unfiltered `RunAll` merge gate.

**Exit gate:** no known requirement is left untested or unreviewed, actual results are recorded, and all source documents agree with the landed behavior.

## 15. File-level plan

### 15.1 Add

| Path | Purpose |
|---|---|
| `Globals/Events.gd` | Neutral autoload facade and dependency resolution for one active event |
| `Events/EventSession.gd` | Transient state machine, step navigation and terminal lifecycle |
| `Data/Events/EventCatalog.gd` | Surface/Zone mapping, immutable pool loading and deterministic ordered selection |
| `Data/Events/EventDefinitionValidator.gd` | Pure event graph/schema/reference checks |
| `Data/Events/EventLegacyAdapter.gd` | Temporary flat-to-single-step migration helper; removed in Events 5 |
| `Data/Events/ModifierData.gd` | Journey modifier presentation, stats and replacement definitions |
| `Data/Events/Overworld/*.gd` | Migrated generic and Zone Overworld content |
| `Data/Events/Locations/*.gd` | Separate generic and Zone Location content |
| `Events/EventOutcomeResolver.gd` | Neutral validation, previews and typed command preparation |
| `Shootout/EventModifierProjector.gd` | Pure member/Party flat-stat projection and modifier arithmetic |
| `UI/Event/EventPopup.tscn` + `.gd` | Shared modal presentation |
| `UI/Event/EventChoiceButton.tscn` | Reusable dynamic choice row |
| `Location/Location Generation/LocationEventPlanner.gd` | Pure deterministic per-chunk event/combat-eligibility planning |
| `Tests/TestEventCharacterization.tscn` | Retained generated-origin characterization; its pre-Events-1 popup baseline was replaced by `TestEventPopup` |
| `Tests/TestEventCatalog.gd` | Pools, schemas, graph validation, migration and content reachability |
| `Tests/TestEventSession.gd` | State transitions, bounded steps, stale/duplicate input and hold lifecycle |
| `Tests/TestEventPopup.tscn` | Real modal pause/music, mandatory choices, held results, retained outcome dispatch, resource-loss preview/commit, Inventory retry and abandonment flows |
| `Tests/TestEventOutcomes.gd` | Atomic resource/outcome transaction matrix |
| `Tests/TestJourneyModifiers.gd` | Modifier projection, trades, countdowns and domain snapshots |
| `Tests/TestLocationEventPlanner.gd` | Seeded plans, filtering and canonical pool isolation |
| `Tests/TestLocationEventFlow.tscn` | Real generated arrival, modal, encounter return and replay prevention |

### 15.2 Modify

| Path | Planned change |
|---|---|
| `Globals/OverworldEvents.gd` | Restrict to On-Trail Overworld cadence and pool selection; delegate sessions |
| `Actors/Overworld/PlayerOverworldActor.gd` | Remove obsolete event-result stub if no caller remains; keep only distance reporting |
| `Globals/Party.gd` | Atomic event transaction, modifier runtime/projection/countdown and Party snapshot v4 |
| `Globals/InventoryRules.gd` | Reuse/extract candidate planning as needed without changing ordinary loot overflow |
| `Globals/ModalPauseCoordinator.gd` | Reuse unchanged unless tests expose a shared ownership defect |
| `Nodes/Scene Manager/SceneManager.gd` | Event modal control, Inventory return flow, modifier result hook and generated-origin context |
| `Nodes/Scene Manager/SceneManager.tscn` | Authored EventPopup on layer 7 |
| `UI/OverworldEvent/OverworldEventPopup.*` | Removed; callers migrated to the SceneManager-owned shared popup |
| `UI/Journal/Journal.*` and Inventory tab | Explicit Inventory-only held-event return contract; no unrelated tab navigation |
| `Shootout/EncounterRequest.gd` | Add `location_event` source and validation coverage |
| `Shootout/Shootout.gd` | Apply projected journey stats in `getModifiedStat()` |
| `Location/Location Generation/GeneratedLocationSession.gd` | Session format 3, three-action arrival plans/resolution and strict import/export |
| `Location/Location Generation/LocationMapBase.gd` / `LocationMap.gd` | Settled-arrival event offers, modal guards and generated-origin metadata |
| `Data/Location Generation/*.gd` | Validated event cadence/combat-chance knobs where enabled |
| `Globals/GeneratedLocations.gd` / `Globals/TrailExpedition.gd` | Preserve their respective session owners and audit format-3 arrival state |
| `Globals/SaveGame.gd` | Save format 10 migration, modifier audits and chunk-event cross-references |
| `Globals/NewGameCoordinator.gd` / `project.godot` | Events reset registration/autoload and Party-owned state reset |
| `Tests/TestOverworldEvents.*` and encounter/session/save/reset suites | Extend production integration and failure-path coverage |
| `Tests/TestContentLint.gd` | Shared schema/reference/graph/modifier/location-rule validation with teeth |

## 16. Test and acceptance matrix

| Requirement | Primary automated proof |
|---|---|
| On-Trail Overworld cadence | Off-Trail distance produces no roll/accumulation; injected RNG gives repeatable triggers |
| Canonical Zone/surface pools | Every Zone generic/Zone mapping is exact and no other surface/Zone id appears |
| One to three choices | Valid one/two/three-step paths; fourth step, cycles, missing outcomes and orphans fail |
| Player must choose and cannot move | Real Input popups block movement and cancel/close; valid choices restore control once |
| Result description before effects | Party/Quest/Location state is unchanged until Continue; text and modifier details are visible |
| Resource gain | Whole bundle arrives once at acknowledgement; money/items/resource quantities match authored data |
| Resource loss | Split-stack all-or-nothing removal; insufficient resources change nothing |
| Inventory full retry | No money, items, ids or signals commit; Inventory opens/closes; retry after freeing space succeeds |
| Inventory full abandonment | Leave Reward preserves every existing item and all money, pays no incoming bundle and resolves once |
| No partial abandonment | Mixed money/item/resource bundle has zero accepted components and zero costs |
| Encounter outcome | Result appears first; Continue launches exactly one canonical request; rejected launch stays held |
| Positive/negative modifiers | Correct member or all selected Party fighters receive signed stat deltas |
| Trade and mitigation | Cost and grant/replacement commit together; unavailable resources/target refuse atomically |
| Modifier duration | Exact expiry through victory, defeat, Flee/Vamoose; failed launch and duplicate result do not count |
| Generated first arrival | Only newly discovered chunks plan; initial/resume/open-modal timing is safe |
| Shootout subset | Seed samples include eventless, noncombat and combat-eligible chunks; filtering is authoritative |
| Revisit/restart | Resolved chunks never reopen/reroll; pending events restart at step one with no side effects |
| Exact combat return | Static and expedition origins restore shared scene, session, chunk and exact player position |
| Save/reset | Format-9 migration, strict malformed rejection, fresh-process modifier/chunk restore and New Game reset |
| Content validation | Valid production passes and broken fixture for every new schema/reference/rule fails |

### Focused commands during implementation

Run only suites affected by the current phase. Plain runner fragments are ANDed, so separate selections are intentional:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- Event
godot --headless --path . --script res://Tests/RunAll.gd -- LocationEvent
godot --headless --path . --script res://Tests/RunAll.gd -- JourneyModifiers
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- Save
godot --headless --path . --script res://Tests/RunAll.gd -- EncounterFlow
godot --headless --path . --script res://Tests/RunAll.gd -- BankRobberyFlow
godot --headless --path . --script res://Tests/RunAll.gd -- ContentLint
```

Do not run the complete suite after every edit. The final integration phase ends with unfiltered `RunAll`, content lint and the manual review recorded separately from historical results.

### Manual 640×360 review

- Read a three-choice and three-step event with maximum expected text and image presentation.
- Traverse every choice with mouse and keyboard; verify visible focus and no movement leak.
- Produce all capacity actions, abandon without dropping anything, then repeat with Inventory cleanup and successful retry.
- Confirm modifier name, signed effect, member/Party scope and remaining-Shootout text.
- Launch Overworld and generated-Location encounters and inspect exact return placement/modal cleanup.
- Verify held popup music and previous music restoration through ordinary close, abandonment and combat hand-off.

## 17. Backlog traceability

| Features requirement | Design owner and phase |
|---|---|
| Random On-Trail events | Overworld cadence (Events 0-2, 5) |
| Modal title/description/options and movement lock | Shared popup and SceneManager layer (Events 1) |
| Overworld distance and generated chunk triggers | §10-11 (Events 1 and 4) |
| Only some chunks permit Shootouts | `allows_shootout` planning/filtering (Events 4) |
| Separate Overworld/Location and Zone content | `EventCatalog` (Events 1 and 5) |
| Mandatory choice and maximum three steps | Session state machine/validator (Events 1) |
| Start Shootout | Held encounter preparation and launch (Events 1, 4) |
| Gain/lose a resource | Atomic event transaction (Events 2) |
| Positive/negative Shootout-count modifier | Party modifier state and combat projector (Events 3) |
| Single member/whole Party | Modifier scope validation/projection (Events 3) |
| Trade resource for positive/weaker negative modifier | Atomic trade and `replaces` mitigation (Events 3) |
| Nothing happens | Preserved `none`/`text` kinds (Events 1) |
| Outcome shown then dismissed | RESULT_HELD and Continue (Events 1-2) |
| Resource arrives on dismissal | Acknowledgement-time Party commit (Events 2) |
| Full-space warning and Journal management | Manage Inventory/Continue retry (Events 2) |
| Player may abandon incoming reward instead of dropping | Explicit Leave Reward resolution (Events 2) |

## 18. Completion criteria

The feature is complete only when all applicable statements are true:

- Overworld events occur only On Trail and generated-Location events use separate catalogs.
- Different canonical Zones provide intended content on both surfaces without pool leakage.
- Newly discovered chunks deterministically offer no event, noncombat content, or Shootout-capable content; encounter eligibility is limited to a subset.
- The player cannot move or dismiss before resolving a choice, and every event ends within three choices.
- Every terminal choice shows a readable outcome and requires an explicit Continue action.
- Resource gains/losses and modifiers execute exactly once, with no pre-acknowledgement Party mutation.
- A capacity refusal neither partially pays nor changes existing Party items. Manage Inventory supports retry, and Leave Reward safely abandons the complete incoming bundle for a player who does not want to drop other items.
- Positive/negative, member/Party, traded and mitigating modifiers affect combat and expire after the correct number of completed Shootouts.
- Encounter results launch only after acknowledgement and return to the exact Overworld or generated-Location origin.
- Restart preserves active modifiers and chunk decisions, not transient UI or pending rewards, and no result duplicates.
- All production references pass lint; affected focused suites, save/restart and full integration checks pass; the 640×360 review and source documentation reflect actual behavior.

## 19. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Shared modal leaves movement or pause/music locked | Use SceneManager plus ModalPauseCoordinator, balanced counter tests and real scene hand-offs |
| Legacy resolver still pays immediately | Drive every existing kind through RESULT_HELD and grep/fail legacy callers after migration |
| Abandonment removes existing or partial rewards | Restrict to held `loot` after actual `insufficient_capacity`; assert deep Party equality and no accepted components |
| Trade spends but modifier grant fails | Build all resource, inventory, replacement and modifier candidates before one Party commit |
| Modifiers decrement at launch or per turn | Attach stats to fight data but decrement only in SceneManager's acknowledged result guard |
| Chunk event rerolls on revisit/restart | Persist seeded plan metadata before UI and never overwrite existing records |
| Initial event interrupts generation | Open only after resume readiness/safe ACTIVE arrival and gate all other Location overlays |
| Expedition combat guesses a scene path | Capture and forward explicit descriptor/session/scene/chunk origin context |
| Additional content changes an old chunk's outcome | Load the saved plan id rather than replanning; reject removed content ids during save audit |
| UI receives writable domain state | Deep-copy catalog/session/fight projections and revalidate every command by stable id |
