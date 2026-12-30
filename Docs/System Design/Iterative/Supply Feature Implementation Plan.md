# Supply Feature Implementation Plan

**Status: ready for implementation; Supply itself is not implemented.** This is the code-level execution plan for [Supply Feature](../../Supply%20Feature.md), whose §§1–8 contain the resolved gameplay, balance, and content decisions.

Stats Phases 0–6 are complete and the unfiltered suite passes 122/122. The Cylinder correction in [Cylinder Length and Pattern Fix Plan](Cylinder%20Length%20and%20Pattern%20Fix%20Plan.md) is complete. Supply Phases 0–5 are implemented; complete unfiltered `RunAll` passes 133/133.

## 1. Scope and non-goals

### First-iteration scope

- Derived Prog/Fettle/Kilter supply ledgers.
- On-Trail automatic attrition using Cheap and Medium items only.
- Prog injury, Fettle loss of activatable buffs, and Kilter damage/repair.
- Drinks/Cigarettes/Girlies activated from the Journal inside Locations.
- Camping and freeform Chuck meals with per-meal caps and two durations.
- Supply inventory/HUD, Town/Trail lifecycle, vendor stock, save/reset, validation, and tests.

### Explicit non-goals

- No Sleep supply, healing consumables, character recipes, or inventory equipment slots.
- No Shootout belt assignment, bankable gear, minigame-resource conversion, mandatory departure stock, direct Stagecoach-damage Events, or Chuck speed buffs.
- No Expensive automatic consumption or Expensive contribution to Prog/Fettle HUD totals.
- No second inventory, price table, party roster, Cylinder owner, save owner, or event-outcome ledger.
- No production implementation before the Supply decisions recorded in §2 and `Supply Feature.md` are implemented consistently.

## 2. Resolved decisions

All Supply decisions are closed. The following were the final blockers and are now fixed requirements:

| Decision | Resolved answer |
|---|---|
| Carrot resistance | **+10 percentage points Bleed resistance**; convert to `+0.10` normalized before the final combat tick clamp. |
| Reload/Jammed behavior | **No interaction.** Reload/Jammed are special Chambers, not regular numeric Chambers; Cigarette modifiers never change them. |
| Wild West | Each numeric Chamber rolls independently to **any numeric result 0–3 inclusive**, including zero, once at activation; persist exact per-Chamber results. |
| Production sprites | Use existing authored assets under `Assets/`; every item table in `Supply Feature.md` records its `res://` path. Camp uses `Meal1.png`; Tools uses `WagonParts.png` as the documented shared fallback. HUD icons are under `Assets/Icons/` (`Prog.png`, `Fettle.png`, `Kilter.png`). |

`Supply Feature.md` §12.2 is the canonical completion record.

## 3. Architecture and ownership

```text
ItemCatalog + SupplyBalance
        | stable definitions/caps/knobs
        v
SupplyRules (pure RefCounted helpers)
        | derived projections and transaction plans
        v
Supplies autoload (Supply domain coordinator)
        | owns wagon damage, active buffs, duration/cadence/trigger state
        | commands and signals
        +------> Party       (items/money/roster/injury/equipment; never duplicated)
        +------> Locations   (On/Off Trail, departure, Town entry)
        +------> OverworldEvents / generated Locations / Events / SceneManager
        +------> Vendors     (stock/prices/purchases)
        +------> SaveGame    (versioned payload + NewGameCoordinator reset)
        +------> Shootout    (canonical stat/Cylinder projection and duration)
```

| Concern | Canonical owner | Must not do |
|---|---|---|
| Item definitions, stack limits, prices, tracks, activation data | `Data/Items/ItemCatalog.gd`, extended with `itemType: "supply"` | Reuse consumable/resource categories or create a competing catalog |
| Balance knobs/caps/tier effects | `Data/Supplies/SupplyBalance.gd` | Duplicate caps in UI, camping, or combat code |
| Pure calculations | `Globals/SupplyRules.gd` | Mutate Party, nodes, RNG, signals, or project UI |
| Supply lifecycle state | `Globals/Supplies.gd` (new autoload) | Own another item stack, define recipes in UI, or overwrite Party stats directly |
| Existing ownership | `Party`, `Locations`, `Vendors`, `Events`, `SceneManager`, `SaveGame` | Be bypassed by a Supply coordinator or a UI callback |
| Cylinder combat behavior | `ShootoutCylinderManager` after the Cylinder Length/Pattern fix | Share the ordinary replacement layer with Cigarettes |
| UI | `UI/Supplies/*`, `UI/Journal/Tabs/*` | Calculate prices, ingredient caps, consumption, or repair |

### Ownership invariants

1. Party item instances remain in Party inventory; `Supplies` reads canonical read-only snapshots and calls exact Party commands.
2. UI receives deep-copied snapshots. UI totals are display-only; domain commands re-resolve definitions and prices.
3. Every activation/attrition/cook/repair command is validated before commit, atomic, and idempotent against stale repeats.
4. Failed commands do not consume items, advance distance, alter buffs, change wagon damage, allocate ids, or emit success signals.
5. On/Off Trail is authoritative through `Locations`, never inferred from scene type, node visibility, or HUD state.
6. No Supply code writes Actor.max HP/stat dictionaries directly. Supply effects flow through the existing canonical stat/MxHP projection.

## 4. Data and transaction contracts

### 4.1 `itemType: "supply"` definition

Extend `Data/Items/ItemCatalog.gd` rather than inventing another ownership catalog:

```gdscript
"apple": {
    "definitionId": "apple",
    "itemType": "supply",
    "supplyKind": "chuck",
    "supplyTrack": "prog",
    "priceTier": "cheap",
    "unitPrice": 3,
    "stackLimit": 8,
    "autoUseUnits": [1, 3],  # inclusive min/max; [] means ineligible
    "activation": {
        "kind": "meal_ingredient",
        "stat": "mxHp",
        "amount": 1
    },
    "droppable": true,
    "sprite": "res://Assets/Comestibles/Apple.png"
}
```

- Required for every definition: `definitionId`, `itemType`, `supplyKind`, `supplyTrack`, `priceTier`, `unitPrice`, `stackLimit`, `autoUseUnits`, `activation`, `droppable`, `sprite`.
- `supplyKind`: `chuck`, `drink`, `cigarette`, `girlie`, `parts`, `tools`, `camp`.
- `supplyTrack`: `prog`, `fettle`, `kilter`, `none`.
- `priceTier`: `cheap`, `medium`, `expensive`.
- `autoUseUnits`: inclusive `[minimum, maximum]`; `[]` means ineligible. Expensive items must be `[]`.
- Activation data must not reuse minigame-resource or Shootout-belt semantics.

Other examples:

```gdscript
"whiskey": {
    "supplyKind": "drink", "supplyTrack": "fettle",
    "priceTier": "cheap", "unitPrice": 5, "stackLimit": 4,
    "autoUseUnits": [1, 1],
    "activation": {
        "kind": "leisure", "targetScope": "member",
        "effects": [{ "stat": "sand", "amount": 2 }],
        "shootouts": 1
    }
}

"gin": {
    "priceTier": "expensive", "autoUseUnits": [],
    "activation": { "kind": "leisure", "targetScope": "member",
        "effects": [{ "stat": "style", "amount": 4 }], "shootouts": 1 }
}

"cowboy_unused_example_do_not_author": {} # never add a placeholder definition
```

`Data/Supplies/SupplyBalance.gd` holds all numeric knobs and the meal-cap table:

| Knob | Value |
|---|---:|
| Prog travel cadence | 20 actual Overworld tiles |
| Prog/Fettle/Kilter roll chance | 50% independently |
| Empty-Prog penalty | 2 effective MxHP to every recruited member |
| Empty-Kilter penalty | +1 wagon damage level, capped at Busted |
| Meal duration | 100 actual tiles or 4 completed Shootouts, whichever expires first |
| Leisure duration | 1 completed Shootout |
| Camp store stock per Trail | 2 |
| Consumption feedback | 1 second |
| Wagon-speed floor | 85% of base speed |

Use the exact meal-cap table and tier effects from `Supply Feature.md` §§6–8; do not repeat different values in code or UI.

### 4.2 Pure `SupplyRules` API

Implement pure, side-effect-free methods:

```gdscript
static func projectTotals(inventory: Array, catalog: Dictionary) -> Dictionary
static func planAutomaticConsumption(track: String, triggerId: String,
    inventory: Array, catalog: Dictionary) -> Dictionary
static func previewMeal(selection: Array, partyLevel: int) -> Dictionary
static func wagonEffects(level: int) -> Dictionary
static func previewRepair(level: int, toolQuantity: int) -> Dictionary
static func advanceDuration(duration: Dictionary,
    actualTiles: float, completedShootouts: int) -> Dictionary
```

- `projectTotals()` returns `prog`, `fettle`, `kilter`, `campsRemaining`, current wagon level, and active-duration summaries.
- Prog/Fettle totals include only Cheap/Medium eligible auto-consumable items. Kilter is Parts only; Camp/Tools never contribute.
- `planAutomaticConsumption()` returns `{ok, consumed: Array, penalty: String, feedback: Array}` and never consumes. If starting eligible stock is zero, the successful 50% roll returns a penalty and consumes nothing.
- Cheapest-first sorting uses canonical `unitPrice`, then `definitionId`.
- Cost is an inclusive integer auto-use range per definition, resolved deterministically per trigger/definition. If cheapest stock is short, cascade to the next item. Never infer zero penalty merely because final consumed stock was insufficient.
- `previewMeal()` returns ingredient totals, capped stat effects, remaining durations, target member keys, and validation reasons. Caps are per meal, party level captured at Cook.
- `wagonEffects(level)` returns one exclusive tier's total effects, not stacked copies.

### 4.3 `Supplies` commands and signals

```gdscript
func consumeForTrigger(track: String, triggerId: String) -> Dictionary
func onActualDistance(rawUnits: float, sourceId: String) -> Dictionary
func onChunkFirstDiscovered(sessionId: String, chunkId: String) -> Dictionary
func onEventSettled(settlementId: String, result: Dictionary) -> Dictionary
func onShootoutCompleted(resultId: String, outcome: String) -> Dictionary
func activateLeisure(instanceId: String, definitionId: String, targetMemberKey := "") -> Dictionary
func startCamp() -> Dictionary
func previewMeal(selection: Array) -> Dictionary
func cookMeal(selection: Array) -> Dictionary
func repairWithTool(instanceId: String) -> Dictionary
func onTrailStarted(departureId: String) -> Dictionary
func onTownEntered(townId: String) -> Dictionary
func exportState() -> Dictionary
func importState(payload: Dictionary) -> Dictionary
func resetForNewGame() -> void
```

Signals:

- `supplyChanged(snapshot)` — read-only HUD/Journal projection.
- `supplyConsumed(entries)` — consumption feedback for exactly one commit.
- `wagonChanged(level)` — wagon tier and speed/debuff projection.
- `campOpened(snapshot)` — after a Camp was actually consumed and Camp opened.
- `mealCooked(result)` — after a fully atomic Cook.

Return a stable `{ok, code, ...}` result on every command. UI only reads and invokes these commands; it never mutates Party arrays or coordinator state directly.

### 4.4 Persistent state

`Supplies` owns only:

- `wagonDamageLevel: 0..3`.
- One active meal per Trail (global definition/source id, capped effects, target member keys, `remainingTiles`, `remainingShootouts`).
- Active Leisure modifiers: source/instance ids, definition id, target scope/member key, stat/Cylinder effects, `remainingShootouts`, and rolled Cylinder payloads.
- Actual travel remainder before the next Prog trigger and remaining meal distance.
- Settled trigger ids (`prog:<departure>:<bucket>`, `chunk:<session>:<chunk>`, `event:<session>`).
- Deterministic roll seed/counter data or deterministic trigger-derived hashes, preventing save/load rerolls.
- Current Trail departure id and Camp stock through `Vendors`.

Derived, never independently serialized: Prog/Fettle/Kilter HUD totals, camps remaining, display projections, hover text, cheapest-first ordering.

Party continues to own item stacks, roster, journey injury, equipment, and existing Event modifier snapshots. SaveGame owns versioned payloads and migration/defaulting; NewGameCoordinator owns coordinated reset.

## 5. Iterative phases

### Phase 0 — Decisions, schema, and fixtures

- [x] Confirm the resolved decisions in §2 are encoded in catalog/effects/tests: Carrot +0.10 normalized, special Chambers unaffected, Wild West independent 0–3 rolls, production sprite paths.
- [x] Add supply definitions for all resolved items in `ItemCatalog` using `itemType: "supply"`.
- [x] Add `Data/Supplies/SupplyBalance.gd` with exact balance/caps/tier effects.
- [x] Add `SupplyRules` pure projection/planning tests before any domain mutation.
- [x] Verify legacy `consumable`/`resource` items and Trail Return conversion remain unchanged.
- [x] Add content fixtures for valid Cheap/Medium/Expensive items and malformed ranges/types.

Exit: schema is lint-valid, no pending decision blocks the first phase, and old tests remain green.

### Phase 1 — Catalog, pure rules, and vendor commerce

Production:

- [x] Implement `SupplyRules.projectTotals()` and automatic planning with Cheap/Medium filtering, inclusive ranges, cheapest-first/cascade logic, deterministic rolls, and no mutation.
- [x] Implement canonical Party exact-consume command(s) if the existing API cannot guarantee all-or-nothing split-stack consumption.
- [x] Add Supplies autoload with `exportState`/`importState`/`resetForNewGame` and no inventory duplication. Register it in `SaveGame.COMMIT_ORDER`/`DOMAIN_NODES` and `NewGameCoordinator.DOMAIN_ORDER` using the existing migration/default-owner conventions; do not create a separate save owner.
- [x] Extend `InventoryRules.STACKABLE_TYPES`, `ItemCatalog.SUPPORTED_ITEM_TYPES`, and `ItemCatalog.makeStackable()/validate()` for `supply`. Ordinary `consumable` stays the only `RESERVABLE_ITEM_TYPES` member; supply is not Shootout-belt content.
- [x] Extend `VendorCatalog` general-store offers for all Supply definitions and their authored `unitPrice`.
- [x] Generalize fixed-stock quantities so each general store stocks two Camp items per Trail while ordinary supplies remain unlimited. General-store `stock.offers` is currently unlimited, and general-store snapshot/buy paths currently do not read `stock.fixedOffers`. Add a general-store bounded offer path with `offerId`, `definitionId`, `stockRemaining`, and deterministic per-departure reset; reuse `_buildFixedStockOffers()`/`_consumeFixedOffer()` for bounded definitions and preserve ordinary unlimited offers.

Tests:

- [x] `TestSupplyRules.gd`: Prog/Fettle/Kilter derived totals, Expensive exclusion, split stacks, range determinism, cascade/partial behavior, and zero-penalty timing.
- [x] `TestSupplyVendor.gd`: every supply offer, canonical prices, unlimited ordinary items, exactly two Camps per store/Trail, money/capacity atomicity.
- [x] `TestItemCatalog`/`TestContentLint`: every required definition/schema field and no `resource`/`consumable` semantic leaks.

Exit: buying and exact-consuming items is deterministic and atomic; derived HUD totals never include Expensive items or Camp/Tools.

### Phase 2 — Triggers, depletion, wagon, and repair

Production:

- [x] Wire actual Overworld travel through `PlayerOverworldActor._physics_process()` / `OverworldEvents.add_distance()`. **Current distance is raw displacement units, not tile units:** the tileset is 24×12, actor speed is 350 units/second, and existing event cadence is 600-unit buckets. Preserve each movement delta's x/y components through the boundary. Convert actual tiles once, isometrically: `tileDistance = sqrt((delta.x / 24.0)^2 + (delta.y / 12.0)^2)`; sign-independent movement and diagonal vectors normalize consistently. Reject Off-Trail, paused/modal, teleport, return-jump, and large repositioning displacement (>256 units).
- [x] Track Prog once per 20 converted tiles with remainder and independent RNG/cadence from OverworldEvents. Add `SupplyRules.TILES_PER_SUPPLY_TRIGGER = 20`; test the exact `delta = Vector2(24, 0) -> 1`, `Vector2(0, 12) -> 1`, `Vector2(24, 12) -> sqrt(2)` normalization and threshold remainders. Do not treat raw scene units as tiles.
- [x] Wire generated chunk first-discovery through `GeneratedLocationSession`/`LocationMapBase`, excluding initial entry, revisits, backtracking, scene load, and cancelled crossings. `discover()` emits for the entry chunk too, so filter `chunkId == session.entryChunk`; key settled arrivals by both session `instanceId` and chunk id, not session id alone. Hydrated `importState()` sessions must not replay discovery.
- [x] Wire `Events.closed(result: Dictionary)` settlement exactly once for `committed`, `reward_abandoned`, and accepted `encounter_launched`. Never roll for `cancelled`, `result_refused`, `none`, pending, failed, or direct-Shootout arrivals. There is no universal Event-window id today: introduce an Event-owned settlement id/nonce in `EventSession` (incremented on new start, included in `getView()` and `closed`) and persist it through Event start/close/import; deduplicate by that id, never by `source_id`, event definition id, or choose count.
- [x] Connect Shootout completion only through SceneManager’s guarded result seam, counting victory/defeat/flee/Vamoose exactly once. `SceneManager._on_shootout_ended()` currently calls `Party.consumeCompletedShootout()` itself. Replace that direct call with one shared completion fan-out that preserves the single Party decrement, then forwards the same acknowledged result to Supplies and any other duration consumers; rejected launches/failed loads never enter it. Result ids are not persisted globally, so deduplicate on SceneManager’s `_shootoutContext.handled` plus an assigned result id/context id rather than emitting another global completion signal.
- [x] Implement zero-Prog starvation: every recruited member receives `2 × injuryRate` raw injury per successful empty-Prog trigger, respecting effective MxHP floor 1.
- [x] Implement Kilter damage 0–3 and Tools: one Tool repairs one level, only On Trail in Overworld/Locations, never automatically consumed.
- [x] Project wagon tier effects: base stats/MxHP, Style/Sand, and one effective-speed lane with an 85% base-speed floor.
- [x] Implement Town reset: journey injury reset, wagon to Undamaged, Supply meal/Leisure/Kilter buffs/debuffs cleared once, unused supply items retained. Abandon Trail uses the same route; non-Town Vamoose does not invent reset.

Tests:

- [x] `TestSupplyTriggers.gd`: exact 20-tile cadence, invalid distance, chunk first-discovery/entry exclusion, event dedup/failure cases, Shootout outcomes and rejected launches.
- [x] `TestSupplyDamage.gd`: starvation rate/penalty/floor/roster scope, wagon progression/repair/repair-disabled states, and no Kilter when Parts cover the trigger.
- [x] `TestSupplyLifecycle.gd`: Town/Abandon/Vamoose routes and inventory/resource-conversion preservation.

Exit: automatic Prog/Fettle/Kilter behavior is once-only, deterministic, and authoritative On-Trail-only; travel remains possible at zero Fettle/Prog.

### Phase 3 — Journal Leisure activation and Cylinder layer

Dependency: the [Cylinder Length and Pattern Fix Plan](Cylinder%20Length%20and%20Pattern%20Fix%20Plan.md) must be implemented first or landed in coordination with this phase.

Production:

- [x] Extend Journal Inventory out-of-combat Use from maps-only to a validated command dispatcher for `drink`, `cigarette`, `girlie`, and `tools`.
- [x] Require On Trail and a Location for Leisure; Overworld/Town/Off-Trail/Shootout/transition are disabled with readable reasons.
- [x] Add member selection for Drinks/Cigarettes; Girlies target every recruited member, including a benched fifth.
- [x] Consume exact item instances at confirmation; previews/target changes/cancel before confirmation do nothing.
- [x] Apply Drink stat values, Girlie +2 family Lead, and Saloon Madam +4 to Revolver/Rifle/Shotgun only; do not affect Explosive belt items/Lasso/Melee.
- [x] Leisure buffs last one completed Shootout. Recasts of the same definition/member replace that buff; different definitions stack independently and retain source identity.
- [x] Implement the separate Supply Cylinder layer: Church Goers min Graze, Gold Rush even +2, Good Samaritan odd +2, Virginio first +3/second −3, and Wild West's activation-time per-Chamber 0–3 rolls including zero. Ordinary in-fight replacement cannot erase this layer.
- [x] Church Goers and Natural Gunslinger use the highest quality floor; numeric Chambers clamp 0–3. Reload/Jammed special Chambers never interact with Cigarette modifiers.
- [x] Use `getCombatStat()`/canonical Cylinder projection; no direct Actor stat writes.

Tests:

- [x] `TestSupplyActivation.gd`: contexts, targets, all five roster members, recast replacement/independent stacking, exact consumption, duration/reset, no belts/Moves.
- [x] `TestSupplyCylinders.gd`: every Cigarette, separate-layer replacement, highest floors, index parity, clamp, special Chambers unaffected, and persisted independent Wild West 0–3 rolls including zero.
- [x] `TestJournal.gd`/`TestInventoryTab.gd`: Use dispatch, target selection, disabled reasons, and no map regressions.

Exit: deliberate activations are atomic and target-correct, never accidental attrition or duplicate effects.

### Phase 4 — Camping and meals

Production:

- [x] Add `UI/Supplies/CampScreen.tscn` with ingredient selection, live preview, uncapped sum, cap values, final effects, and both duration limits.
- [x] Camp button consumes exactly one Camp and opens the screen immediately; no cancel/refund after button press.
- [x] Disable camp at zero Camps, active meal, Off Trail, transition/modal, or during an existing camp flow.
- [x] Freeform duplicate Chuck selections are legal. There is no recipe list or character ownership requirement.
- [x] `cookMeal()` caps each stat's ingredient contribution per meal at cooking-time party level, snapshots all recruited members, consumes exact ingredient stacks, and creates the meal atomically.
- [x] Meal grants no healing, no HP/injury recovery, and no standalone supply restoration.
- [x] One active meal blocks another camp; expiry is whichever of 100 actual tiles or 4 completed Shootouts occurs first. Town/Trail reset clears it.

Tests:

- [x] `TestCamping.gd`: Camp stack/stock, no cancel, active-meal block, duplicate ingredients, cap table at every level and later levels, exact atomic consumption, failure parity, target-all-recruited-members, and both durations.
- [x] `TestMealProjection.gd`: MxHp is applied before journey injury; other stats use canonical derived paths; Level capture does not recalculate after level-up.

Exit: Camp creates one capped, party-wide meal with deterministic durations and no duplicate camp or healing exploit.

### Phase 5 — HUD, persistence, validation, and full QA

Production:

- [x] Add `UI/Supplies/SupplyHud.tscn` top-left Prog/Fettle/Kilter icons and numbers, Camp button, current wagon tier, and Camp quantity from Party inventory.
- [x] Show it only On Trail in Overworld/Locations; hide Off Trail, Town, and Shootouts. Provide focus/hover zero-penalty help for keyboard/controller as well as mouse.
- [x] Show consumed item sprite and signed quantity for 1 second with subtle upward motion. Do not count that feedback as another trigger.
- [x] Add Inventory supply details (track, auto-use behavior, deliberate effect, target, duration, price/stack) and Character modifier rows with remaining duration.
- [x] Add Supply validation to `TestContentLint`: every definition id/kind/track/tier/price/stack/range/effect, Expensive ineligibility, saloon scope, cap coverage, activation contexts, sprite/fallback, and trigger references.
- [x] Persist/export/import wagon, meal/Leisure targets/durations/rolls, cadence/settled triggers/RNG, Camp stock and actual item stacks; derive HUD totals after import.
- [x] New Game resets every Supply domain via its canonical owner.

Tests:

- [x] `TestSupplyHUD.tscn`: 640×360 mouse/keyboard/controller, focus, hidden contexts, tier display, 1-second feedback, disabled reasons, and scrolling.
- [x] `TestSupplyPersistence.gd`: Save/Continue/New Game exact restoration, no duplicate triggers, no rerolls, active durations and Camp stock.
- [x] `TestContentLint.gd`: every invalid supply schema/fixture fails closed.
- [x] Full combat/progression and complete unfiltered `RunAll` with adequate timeout.
- [x] Validate every production sprite path from §8 exists; perform manual 640×360 acceptance of HUD, Inventory, Character, and camping.

Exit: production HUD/UI, persistence, content validation, full tests, and art/fallback policy are complete.

## 6. Core acceptance matrix

| Area | Must pass |
|---|---|
| Expensive activation-only | Apple Jack, Gin, Saloon Madam and Camp never auto-consume or affect Prog/Fettle totals/zero checks; deliberate activation still works. |
| Cheapest-first | Cheap/Medium definitions sort by canonical price then id, split exact stacks, cascade without phantom penalty. |
| Prog cadence | One 50% roll per 20 actual On-Trail tiles; off-trail/paused/teleport/return movement cannot roll or bank distance. |
| Fettle | Only first new-chunk discovery, never entry chunk or revisit/backtracking/scene load; zero Fettle never blocks entry. |
| Kilter | One roll per settled Event window, including flavor/none/text/reward-abandoned/accepted-encounter; no pending/failed/direct-Shootout rolls. Busted clamps. |
| Starvation | Successful empty-Prog roll adds 2×injuryRate injury to every recruited member, effective MxHP floor 1, travel remains available. |
| Activation | Drinks/Cigarettes target one member; Girlies/meals affect all five; no belts, no Moves, no duplicate charges. |
| Camping | Stack limit 1, stock 2 per store/Trail, no active-meal camp, no cancellation, exact ingredients, cap at cooking level, 100 tiles/4 Shootouts. |
| Cylinder | Separate Supply layer, 1-based odd/even, clamp 0–3, max floors, Wild West one saved activation roll, no compounding. |
| Lifecycle | Trail Return/Town/Abandon/Vamoose preserve unused supplies, reset injury/wagon, clear Supply effects once; minigame resources never convert supply items. |
| Persistence | Save/Continue/New Game restore/reset items, wagon, buffs/targets/durations/RNG/cadence/Camp stock exactly. |
| UI | HUD/context hiding, disabled reasons, focus/hover, 1-second consumption feedback, 640×360 controller navigation and scrolling. |

## 7. Production/test ownership index

| Concern | Production files | Primary tests |
|---|---|---|
| Supply definitions and balance | `Data/Items/ItemCatalog.gd`, `Data/Supplies/SupplyBalance.gd` | `TestItemCatalog`, `TestContentLint` |
| Pure rules and projections | `Globals/SupplyRules.gd` | `TestSupplyRules`, `TestSupplyVendor` |
| Domain/lifecycle/commands | `Globals/Supplies.gd`, `Globals/Party.gd`, `Globals/Locations.gd`, `Globals/Events.gd`, `Events/EventSession.gd`, `SceneManager` | `TestSupplyLifecycle`, `TestSupplyDamage`, `TestSupplyPersistence`, `TestSupplyTriggers` |
| Travel/chunk/Event/combat triggers | `Globals/OverworldEvents.gd`, `Actors/Overworld/PlayerOverworldActor.gd`, generated Location session/map classes, `Globals/Events.gd`, `SceneManager` | `TestSupplyTriggers`, generated-Location suites, Shootout suites |
| Commerce/stock | `Data/Vendors/VendorCatalog.gd`, `Globals/Vendors.gd`, vendor stock generator | `TestSupplyVendor`, `TestVendorData`, `TestVendorStock`, `TestSaveGame` |
| Leisure/camping/buffs | `Globals/Supplies.gd`, `Globals/SupplyRules.gd`, `Globals/Party.gd`, `Shootout/Shootout.gd`, `Shootout/ShootoutCylinderManager.gd` | `TestSupplyActivation`, `TestSupplyCylinders`, `TestCamping`, `TestMealProjection` |
| UI | `UI/Supplies/*`, `UI/Journal/Tabs/InventoryTab.gd`, `UI/Journal/Tabs/CharacterTab.gd`, `UI/Journal/ItemSlotButton.gd` | `TestSupplyHUD`, `TestJournal`, `TestInventoryTab`, `TestCharacterTab` |
| Save/validation | `Globals/SaveGame.gd`, `Globals/NewGameCoordinator.gd`, `Tests/TestContentLint.gd` | `TestSaveGame`, `TestSaveRestart`, `TestNewGameReset`, `TestContentLint` |

Implement one phase at a time and do not call Supplies complete until the acceptance matrix and complete unfiltered suite pass. `Docs/System Design/Testing.md` must be updated with the Supply suites and canonical commands in the same change.

## 8. Review findings (2026-12-30)

**Status: RESOLVED (2026-12-30) — findings fixed with regression coverage.** These were the high-confidence implementation-review findings for the Supply feature. Fixes: Event settlement IDs carry a unique session epoch so Continue/restart never reuses persisted trigger IDs; Vendors general bounded-stock import validates authored offers/prices/stock limits; Supply import audits canonical Meal caps, durations, effects and authored Leisure effects; SaveGame cross-validates Supply targets against recruited/departed Party members; CampScreen/HUD close the transient camp flow on context/scene change without refund; Cigarette additive shifts sum before clamping (order-independent); travel emits `supplyChanged` only on triggers/meal expiry, not remainder-only movement; and Prog bucket allocation uses a cached monotonic per-departure counter instead of rescanning settled trigger history.

1. **WARNING — `Events/EventSession.gd:55-56`: Event settlement IDs collide after Save/Continue.** `_settlementNonce` is memory-only while `event:<settlementId>` trigger IDs persist in `Supplies.settledTriggerIds`. After restarting and Continuing, a new Event window can reuse an already-settled ID, causing valid subsequent Events to be treated as `already_settled` and skip their Kilter roll. **Fix direction:** persist/restore the Event-owned nonce, or derive a globally unique window identity from saved state; add a Continue-then-new-Event test.
2. **WARNING — `Globals/Vendors.gd:832-886`: General bounded-stock import is not canonical.** General fixed offers are checked only for resolving to a Supply definition, not against authored `stock.fixedOffers` entries, prices, or stock limits. Malformed saves can import excess Camps or arbitrary Supply offers/prices. **Fix direction:** match every general bounded offer to its authored definition/price and enforce Camp stock 1–2.
3. **WARNING — `Globals/Supplies.gd:1507-1617`: Meal/Leisure import accepts noncanonical payloads.** Duration checks only require positive tiles/Shootouts (100/4 not enforced), effects are not checked against the captured meal caps, and Drink/Girlie effects allow arbitrary nonzero integers (including huge/negative values). **Fix direction:** enforce captured meal caps and normalized resistance caps, authored duration maxima, and effects exactly matching `definition.activation`.
4. **WARNING — `Globals/SaveGame.gd:753-758`: Supply targets are not validated against the Party roster.** Target member keys are only required to be nonempty strings, so unknown members load successfully while an active Meal with an invalid target still blocks camping and projects into combat. **Fix direction:** pass recruited/departed Party member keys into the Supply audit and reject unknown target keys.
5. **WARNING — `Globals/Supplies.gd:646,666-668`: Camp flow can stick permanently after leaving before Cook.** `startCamp()` sets `_campFlowActive = true`, but scene transitions/screen destruction never clear it unless `closeCampScreen()` is called. The player can consume a Camp, leave before cooking, and then every later attempt returns `camp_in_progress` for that Trail. **Fix direction:** clear the flow on Camp-screen exit/scene transition while preserving the consumed Camp (no refund).
6. **WARNING — `Shootout/ShootoutCylinderManager.gd:259-279`: Additive Cigarette modifiers clamp per effect instead of once, so order changes results.** Example: Virginio then Gold Rush produces a second Chamber of 2, while Gold Rush then Virginio produces 0, even though additive shifts should clamp after summing. **Fix direction:** accumulate additive `parity_shift`/`indexed_shift` values per Chamber and clamp once; `numeric_roll` remains an explicit per-Chamber replacement.
7. **WARNING — `Globals/Supplies.gd:819-832`: Travel emits `supplyChanged` on nearly every movement frame.** Each accepted movement updates `progTravelRemainder`, making `exportState() != before` true and forcing full state duplication plus HUD refresh every frame. **Fix direction:** emit only for trigger, penalty, meal expiry, or other meaningful Supply changes, not remainder-only travel.
8. **WARNING — `Globals/Supplies.gd:1012-1023`: Prog bucket allocation rescans the entire settled-trigger history each 20 tiles.** As settled IDs grow, successive Prog triggers require O(n²) prefix/string checks. **Fix direction:** maintain a monotonic per-departure Prog bucket counter instead of deriving it from settled IDs.

### Review recommendation

Address the settlement-ID collision and camp-flow leak first, then canonicalize save/import validation and the Cylinder clamp order, and finally remove the hot-path HUD refresh and Prog-history rescans. Do not mark Supply complete until these findings are fixed and the focused plus full unfiltered suites pass again.
