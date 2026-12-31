# Test Suite Improvement Implementation Plan

**Status: Phases 0-6 implemented and verified. Phase 1 retains two explicitly deferred checks (CLI synthetic chunk fixtures and a real overflowing Supply HUD fixture). The clean unfiltered 2026-12-31 run executed 132 tests in 301.6s with 4 workers: 116 passed and 16 existing content/fixture/defect suites remain tracked in [Issues](../../../Issues.md) and [Testing](../Testing.md).** This plan converts the [test suite review and testing baseline](../Test%20Suite%20Review%20and%20Testing%20Baseline.md) into code-level changes. Agent-facing limits and acceptance rules live in [Tests/AGENTS.md](../../../Tests/AGENTS.md). Test invocation and current subsystem ownership remain in [Testing](../Testing.md).

**Parallel runner follow-up (implemented):** `Tests/RunAll.gd` now runs a bounded dynamic worker pool (`--jobs=N`, default `min(4, processor count)`), schedules slow tests first from a user-data timing profile, tracks independent per-child deadlines, writes logs under `user://test-runs/runall-<pid>/`, and reports summaries in original discovery order. Fixed settings, malformed-map, and Robbing output paths were moved to test-owned temporary roots. `--jobs=1` remains available for sequential debugging; focused sequential and parallel vendor subsets produced matching pass/fail results.

## 1. Scope and constraints

### In scope

- `Tests/` scripts, fixtures, baselines, and shared test helpers.
- A configurable slot-storage test seam in `Globals/SaveGame.gd`.
- A synthetic-input test seam in `Tools/GenerateOverworldMap.gd` for CLI policy tests.
- The two broken Kipley Wilds loot-table references required to make the existing content executable.
- Focused documentation updates when a test command or ownership contract changes.

### Non-goals

- No combat, economy, progression, or generation redesign.
- No production balance pass and no wholesale baseline re-recording.
- No mass deletion of overlapping suites or migration to a third-party test framework.
- No conversion of all UI tests to screenshots, private-method tests, or end-to-end scenes.
- No production behavior change solely to preserve an incidental test expectation.
- No broad refactor of unrelated code while repairing a test.

Preserve existing gameplay behavior unless a task explicitly identifies a defect. The Kipley Wilds table currently authors four rolls; remediation must preserve that data rather than assuming the stale test's two-item expectation is correct.

## 2. Target structure

```text
Tests/
  AGENTS.md
  Support/
    TestStorage.gd          # isolated save/slot roots and cleanup
    BaselineFixture.gd      # explicit read/verify/update policy
    UiTestDriver.gd         # real input and bounded condition waits
    ContentFixtures.gd      # small shared inventory/event fixtures only
  Test*.gd / Test*.tscn     # existing suites; no discovery change
```

`RunAll.gd` continues to discover only root-level `Test*` scripts/scenes, so helpers under `Tests/Support/` are not suites. Do not build a generic assertion framework or rewrite every test to use new helpers. Introduce a helper only when at least two existing suites share the same nontrivial behavior.

### Test categories after remediation

1. **Rules:** small synthetic fixtures and independent expected values.
2. **Domain/integration:** real collaborators for atomic commands, persistence, routing, and lifecycle.
3. **Content:** schemas, references, reachability, and malformed-fixture teeth.
4. **Headless UI:** real Control state/layout plus real input for primary paths.
5. **Characterization:** exact approved seeded or production outcomes, updated only on request.

## 3. Iterative phases

Complete phases in order. Each phase is a separate reviewable change. Do not start broad expectation cleanup while persistence tests can still touch normal saves.

### Phase 0 — Make execution valid and non-destructive

**Status: implemented and verified.** All 14 disk-touching suites and both fresh-process verifiers use isolated test-owned storage; `TestVendorNavigation` parses and passes.

#### 0.1 Restore the vendor-navigation suite

- [ ] In `Tests/TestVendorNavigation.gd:232-233`, replace the physically split quoted `print()` with a valid single-line escaped string or concatenated strings.
- [ ] Run `godot --headless --path . res://Tests/TestVendorNavigation.tscn`; fix only setup/runtime failures directly caused by the parse fix, without rewriting navigation behavior.

#### 0.2 Add configurable slot storage to `SaveGame`

- [ ] Keep `SLOT_DIRECTORY` as the production default, add `var slotDirectory := SLOT_DIRECTORY`, and make `_slotPath()` use it.
- [ ] Replace `SLOT_INDEX_PATH` reads/writes with `slotDirectory.path_join("index.json")`. Add `getSlotIndexPath()` for tests/diagnostics rather than exposing another mutable path.
- [ ] Update `listSlots()`, `_restoreSlotIndex()`, `_persistSlotIndex()`, and `_ensureLegacyImported()` to use `slotDirectory` consistently.
- [ ] Extend `configure()` with `options.slotDirectory`; reset it to `SLOT_DIRECTORY` when omitted so a later configure cannot inherit a previous test root.
- [ ] Keep payload format, migration, slot-id validation, legacy import, and default production paths unchanged.
- [ ] Add `TestSaveGame` coverage proving two service instances with different slot directories cannot see or delete each other's slots or active-slot index.

#### 0.3 Add `Tests/Support/TestStorage.gd`

Implement a small `RefCounted` helper with this contract:

```gdscript
var root: String
var savePath: String
var slotDirectory: String

func _init(testName: String) -> void
func configure(saveGame: Node) -> void
func path(fileName: String) -> String
func cleanup() -> void
```

- [ ] Sanitize `testName`, include `OS.get_process_id()` to avoid collisions, and place artifacts under `user://test-runs/<test>-<pid>/`.
- [ ] `configure()` calls `SaveGame.configure({}, {"savePath": savePath, "slotDirectory": slotDirectory, "activeSlot": ""})`.
- [ ] `path()` supplies test-owned log/vegetation/settings paths; it never returns `DEFAULT_SAVE_PATH` or `user://saves`.
- [ ] `cleanup()` removes only `root` recursively. It must refuse empty, `user://`, `res://`, `DEFAULT_SAVE_PATH`, and the production slot directory.
- [ ] Record the pre-configure `savePath`, `activeSlot`, and `slotDirectory`; restore them after cleanup without deleting or loading from those previous locations.

#### 0.4 Migrate every disk-touching suite to the helper

- [ ] `TestSaveGame`: pass isolated `savePath` and `slotDirectory` in `_makeContext()`; replace `_wipeSlots()` and all `user://saves` literals with the test root.
- [ ] `TestSaveSlots`: configure before `_wipeSlots()`/menu creation; delete only its own root; remove cleanup that resets to and deletes `DEFAULT_SAVE_PATH`.
- [ ] `TestSaveRestart`: configure before `deleteSave()`; remove `_prepareSaveStorage()` deletion of the real index/default/named slots. Move `RESTART_VEGETATION_PATH` and child logs under the helper root.
- [ ] `TestNewGameReset` and `TestSecretClaims`: configure before scene managers, reset commands, or `SaveGame.deleteSave()`; do not restore a production path during cleanup.
- [ ] Migrate the other suites that assign `SaveGame.savePath`: `TestBankRobberyFlow`, `TestExpeditionLocations`, `TestGeneratedLocationExploration`, `TestGeneratedLocationFlow`, `TestLocationEventFlow`, `TestLocationResume`, `TestPokerEconomy`, `TestPrologueFlow`, and `TestSupplyPersistence`.
- [ ] Update `TestPrologueFlow` and `PrologueResumeVerify` to pass/apply both `save=` and `slots=` before any Continue/load call.
- [ ] Update `TestSaveRestart` and `SaveRestartVerify` similarly. The child must configure the isolated slot directory explicitly instead of relying on the fresh process's normal autoload slot state.
- [ ] Replace argument fallbacks that hide missing `save`/`slots` values with prerequisite `_check(false)` plus an early exit.

#### 0.5 Safety gate

- [ ] Add assertions in each migrated suite that `SaveGame.getActivePath()` and `SaveGame.getSlotIndexPath()` are under its helper root before the first write/delete.
- [ ] Grep `Tests/` for `user://saves`, `DEFAULT_SAVE_PATH`, `deleteSave()`, `deleteSlot()`, and direct `savePath` assignments; every destructive call must have an isolation proof in the same suite or child verifier.
- [ ] Run all migrated persistence suites individually. Only after they pass with isolated paths may later phases use unfiltered `RunAll`.

**Exit:** every discovered test parses, all save/slot writes are test-owned, and no test cleanup targets the default save or production slot directory.

### Phase 1 — Fail closed and repair broken regression signals

**Status: implemented with two deferred checks.** Baseline reads now fail closed, Kipley Wilds references and guards are fixed, and targeted assertions/validation are strengthened. `TestOverworldMapCli` no longer locks current missing-chunk/seam defects, but synthetic `--chunk-root` fixtures remain deferred. `TestSupplyHUD` now checks real focus/visibility without claiming an overflow the current seven-row fixture does not produce.

#### 1.1 Make baselines read-only during verification

- [ ] Add `Tests/Support/BaselineFixture.gd` wrapping the canonical serialization in `GenerationCharacterization.gd`:

```gdscript
static func updatesRequested() -> bool
static func readRequired(path: String) -> Dictionary # {success, data, reason}
static func writeRequested(path: String, data: Dictionary) -> Dictionary
```

- [ ] `updatesRequested()` recognizes only `--update-baseline` in `OS.get_cmdline_user_args()`.
- [ ] `readRequired()` distinguishes missing, unreadable, malformed JSON, and wrong root type; it never writes.
- [ ] `writeRequested()` refuses unless `updatesRequested()` is true and reports the written path for review.
- [ ] Replace every auto-record branch in `TestEncounterMetrics`, `TestLocationOverviewProjection`, and `TestLocationOverviewDecoration` with `_check(read.success, ...)` and an early return from the baseline section.
- [ ] Keep same-seed replay, termination, and invariant checks outside baseline comparison. Exact encounter outcomes remain explicit characterization, not ordinary mechanics expectations.
- [ ] Update `Testing.md` with direct per-suite `-- --update-baseline` commands. Do not make `RunAll` silently forward update mode.

#### 1.2 Repair the Kipley Wilds reference and guards

- [ ] In `Data/Events/Overworld/KipleyWildsEvents.gd:36,86`, point both entries to existing `res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipment.gd`; do not change its current four-roll data.
- [ ] In `TestEventCatalog.gd` and `TestEventOutcomes.gd`, use the same existing path and derive expected generated item count from the loaded table's `rolls` rather than hard-coding two or four.
- [ ] After `resolver.prepare()`, require `reward.success`; on failure, report the full result and skip `reward.transaction` access. Apply equivalent guards before indexing choice/outcome/item arrays.
- [ ] Retain an exact authored money-range check only in catalog characterization; transaction application tests should assert conservation/atomicity rather than reroll a second balance snapshot.

#### 1.3 Repair dead and permissive assertions

- [ ] `TestTurnOrder.gd`: remove `_check(true)` and the unused `differing` loop. Inject controlled tie-break sequences so two exact orders and same-seed replay are asserted deterministically.
- [ ] `TestEnemyAI.gd:405,420`: use a fixed probe to require the intended runner-up branch, and require a concrete legal fallback act for an unknown script. Remove the duplicate seed assignment at `:408-409`.
- [ ] `TestEncounters.gd:340`: remove the tautological `legacy.get("teams", legacy) == legacy`; if legacy projection still has a production API, cover it with an input whose projected result differs from its input.
- [ ] Remove duplicate checks at `TestSupplyRules.gd:442-443` and `TestSupplyTriggers.gd:208-209`.
- [ ] `TestOverworldMapProjection.gd`: replace `_check(true)` after double-dispose with public-state assertions: first dispose empties/releases the projection and the second leaves the same state without error.
- [ ] `TestLocationOverviewDecoration.gd`: construct a second background with changed discovery/layout/topology inputs and require an unchanged decoration snapshot; remove the size-only proxy assertion.
- [ ] `TestHerbReachability.gd`: reuse the replay result for seed `3481914202` instead of generating it a third time.
- [ ] `TestSupplyHUD.gd:196-201`: require an observable active intermediate feedback state; assert position/alpha change without an `if activeFeedback` escape hatch.
- [ ] `TestSupplyHUD.gd:227`: after layout, require actual overflow and drive keyboard/controller scrolling to the final ingredient; assert final-row visibility.
- [ ] `TestExplosionEffect.gd`: count separate burst starts and `finished` emissions; require emission to stop between bursts and exactly two completions after restart/replay.
- [ ] `TestRodeos.gd`: require the activation popup and verify its position/cleanup. For the unknown-op fixture, assert warning-safe skip, no stat mutation, and normal completion rather than registration alone.
- [ ] `TestWFCCharacterization.gd`: compare actual `Camera2D` limits and `ChunkGeometry.playableWorldBounds()` instead of two test-local bounds helpers. Move the known terrain-dispatch defect out of permanent success requirements; cover the correct dispatch with a synthetic tileset fixture.
- [ ] `TestInputMap.gd`: require at least one keyboard and one controller event where claimed, and assert `InputEventJoypadMotion.axis_value` direction as well as axis id.
- [ ] `TestOverworldMapTab.gd:766`: require both no focus target for the hidden secret and an invisible marker.
- [ ] `TestJournal.gd:349-357`: locate and assert the actual empty/unavailable view, message, and visibility instead of `child_count > 0`.
- [ ] `TestMealProjection.gd:97`: after successful Cook require `active_meal`, not `camp_in_progress or active_meal`.
- [ ] `TestTrailState.gd:237-242`: require the non-Town script and at least one Location before checking its content.
- [ ] `TestBankRobberyContent.gd`: require at least one Deputy Marshal reveal line before validating its wording.

#### 1.4 Strengthen validation and prerequisite handling

- [ ] `TestContentLint.gd:_validateEffectList()`: report a non-Array `effects` value as a schema failure and return. Add a malformed fixture proving it fails.
- [ ] `TestSaveGame.gd:889-897,910-913,953-954`: change setup `push_warning()` paths to failed checks with immediate section returns.
- [ ] `TestEventOutcomes.gd`, `TestTrailExpedition.gd`, and `TestGeneratedLocationSession.gd`: assert specific rejection reason codes/message fragments and unchanged state, not merely `!success`.
- [ ] `TestQuests.gd`: replace exact validation-error counts with required error fragments; separately assert no unexpected error categories when that distinction matters.
- [ ] `TestOverworldMapCli.gd`: add synthetic complete, incomplete, and seam-overlap inputs. Extend the generator's input-loading seam with an explicit `--chunk-root=<path>` and test-owned output root; require success on complete input and nonzero on each invalid fixture. Do not require current production chunks to remain incomplete or overlapped.
- [ ] Guard indexed accesses in `TestOverworldSpawns`, `TestEventCatalog`, and similar suites with a failed prerequisite plus early return.

**Exit:** no always-true assertions, silent optional checks, missing-baseline passes, or tests requiring known production defects remain in the reviewed sections.

### Phase 2 — Separate mechanics from production balance

**Status: implemented.** Mechanics fixtures and derived expectations now own combat, reward, AI, pricing, vendor, resource, quest, journey-modifier, item-generation, and content-count checks; exact production balance remains only in named content/characterization contracts. Focused affected suites were validated; pre-existing content failures are unchanged.

#### 2.1 Combat and rewards

- [ ] `TestQuestRewards.gd`: load `LegendaryData.legendaries.widowmaker` and assert the granted item preserves its authored name/type/stats, has `rarity == "legendary"`, and receives a Party instance id. Remove the copied `revolverDamage == 25` balance assertion.
- [ ] `TestActs.gd`: retain small fixture arithmetic. For production Move/Item sections, assert routing, consumption, effect kind/target, and before/after deltas derived from loaded payloads; do not repeat production HP totals already covered by `TestEffects`.
- [ ] `TestEffects.gd:466-500`: keep one production-payload execution section, but remove cases duplicated in `TestActs`. Own exact effect semantics here; `TestActs` owns resolver/loadout/targeting behavior.
- [ ] `TestCylinders.gd`: test build/truncation/sum/clamp/priority rules with synthetic Magazines. Move exact production Magazine checks to content validation or delete them when schema/reference coverage already proves the same contract.
- [ ] `TestEnemyAI.gd`: calculate expected scores from small authored weight fixtures and the documented scoring formula, independently of production actor HP/weights. Keep boss-script behavior with controlled HP fractions rather than pinning the boss's current max HP.

#### 2.2 Economy and vendors

- [ ] `TestInventory.gd`: use fixture offer prices from the injected catalog for transaction totals. Keep one independent worked pricing-formula example in `TestVendorData._testPricing()`; do not duplicate the same multiplier/price literals across Inventory, Stock, and UI suites.
- [ ] `TestVendorData.gd`: own the intentional fixed-offer content characterization, including required ids and current stock/price values if those values are design-approved.
- [ ] `TestVendorStock.gd`: derive fixed-offer starting stock and unit price from `VendorCatalog`; assert `totalPrice == unitPrice * quantity`, remaining stock, Party money delta, and no mutation on oversell. Keep deterministic rolled-stock and persistence cases.
- [ ] `TestVendorUI.gd`: use fixture prices and assert displayed totals/state transitions, not production gunstore stock characterization already owned by VendorData.
- [ ] `TestResourceEconomy.gd`: derive stack/conversion expectations from `ItemCatalog` and `ResourceConversion`; use `INVENTORY_CAPACITY - 1` instead of literal `23`. Preserve refusal, stack splitting, capacity atomicity, and no-double-settlement tests.
- [ ] `TestTrailExpedition.gd` and `TestQuests.gd`: construct fund boundaries from `Quests.getQuestFundTarget()` and reward expectations from the objective definition; keep one catalog-level authored-value assertion.
- [ ] `TestJourneyModifiers.gd`: derive the fixture modifier amount from `ModifierData`, while retaining stacking/replacement/order assertions.

#### 2.3 Content counts and statistical checks

- [ ] `TestContentLint.gd`: remove the incidental `supplyCount == 29` and `cutsceneFiles.size() == 93` gates; validate every discovered definition and retain explicit required-id membership only where design requires it. Keep one clearly labeled Supply balance section for approved constants rather than duplicating them through other suites.
- [ ] `TestZoneCatalog.gd`: retain the six-Zone expectation only as a documented canonical-set contract; validate exact required ids rather than treating count alone as coverage.
- [ ] `TestOverworldLocations.gd` and `TestOverworldMapGeneration.gd`: replace hard-coded `11`/`284` with expected membership/geometry derived from `WorldData`, the manifest, and actual authored scene set. Do not bless a new missing chunk merely by lowering a count.
- [ ] `TestItemGeneration.gd`: replace print-only rarity/name output with assertions or remove it; make affix-name checks unconditional for fixtures that require affixes. Read expected affix counts from the rarity/config policy rather than requiring two for every rarity.
- [ ] `TestItemGeneration.gd`, `TestLoot.gd`, `TestOverworldSpawns.gd`, and `TestLocationEventPlanner.gd`: cover individual branches with injected RNG; retain at most one seeded distribution smoke test per meaningful weighting contract.
- [ ] `TestBearHunt.gd`: remove duplicated `seed(777); randi()` bonus prediction and assert the applied bonus is within the authored range with the exact session-point delta.

**Exit:** a routine stat, price, or content-count change fails only the suite that explicitly owns that design/balance contract, not unrelated mechanics and UI suites.

### Phase 3 — Consolidate by failure signal

**Status: implemented.** `TestVendorPersistence` was removed after porting its unique lifecycle, partial-payload, and domain-reset coverage into the real `TestSaveGame`; Character UI assertions moved into `TestCharacterTab`; Move-grant production content is owned by `TestMoveGrantFlow`; Event validation runs once in `TestEventCatalog`; and Zone actor, encounter-pool, and newspaper cases are table-driven. Focused affected suites were validated; existing unrelated content failures remain.

#### Port useful vendor/discovery rejection and reset cases from `TestVendorPersistence.gd` into `TestSaveGame.gd` using the real `SaveGame` coordinator, then delete `TestVendorPersistence.gd` and its `.uid`. Do not retain its local `exportPayload()`/`restorePayload()`.
- [ ] `TestCharacterSheet.gd`: retain calculator/provenance/immutability checks. Move Control tooltip/art interaction assertions to `TestCharacterTab.gd`; derive row expectations from `STAT_ROWS` instead of repeating row counts/order at three sites.
- [ ] `TestMoveGrantFlow.gd`: remove tooltip/art checks already owned by CharacterTab; preserve pressed → Party → Shootout wiring and atomic Move-swap coverage.
- [ ] `TestMoveGrants.gd`: retain projection/command/gating/snapshot cases; keep production grant content in one of the two Move-grant suites, not both.
- [ ] `TestPartyRoster.gd`: remove the fallback to a duplicated `MEMBER_RODEOS` table; missing actor data must fail. Keep source-of-truth and save-cannot-inject-definition checks.
- [ ] `TestEventCatalog.gd` / `TestLocationEventPlanner.gd`: run full catalog validation once; keep only Location candidate, capability, deterministic selection, and arrival-planning assertions in the planner suite.
- [ ] `TestActorAnimations.gd` and `TestEncounterFlow.gd`: table-drive repeated Zone records `(zoneId, actor/encounter/event paths, required resources)` and shared assertions. Keep unique routing/fallback/return behavior in named cases.
- [ ] `TestNewspaper.gd`: table-drive the six Zone fixtures without removing any Zone's distinct authored-data assertions.
- [ ] Add `Tests/Support/ContentFixtures.gd` only for repeated full-inventory/frontier-cache setup used by Event/Quest/Popup suites. Do not move production expected values into a second catalog.
- [ ] Preserve distinct service/menu/restart coverage across `TestSaveGame`, `TestSaveSlots`, and `TestSaveRestart`; shared helpers must not collapse their different failure signals.

**Exit:** each removed assertion has an equivalent or stronger named owner, and no whole suite is deleted solely for sharing fixtures with another suite.

### Phase 4 — Align UI tests with the defined UI scope

**Status: implemented.** Added `Tests/Support/UiTestDriver.gd` and converted primary/close paths in Character, Inventory, Quests, Vendor, Settings, Save Slots, Supply/Camp, and Shootout UI to parsed input. Added disabled/background rejection, overlay focus entry/restoration, fake-provider mutation/refresh coverage, viewport assertions, and Dialog/Character layout corrections. No screenshot framework was added.

#### 4.1 Add `Tests/Support/UiTestDriver.gd`

Implement small async/static helpers:

```gdscript
static func click(tree: SceneTree, control: Control) -> void
static func action(tree: SceneTree, actionName: String) -> void
static func key(tree: SceneTree, keycode: int) -> void
static func waitUntil(tree: SceneTree, predicate: Callable, timeoutMs := 5000) -> bool
static func visibleInViewport(control: Control, viewport: Rect2) -> bool
```

- [ ] `click()` sends motion/press/release through `Input.parse_input_event()` at the Control center, yielding a process frame between events and flushing layout first.
- [ ] `waitUntil()` uses `Time.get_ticks_msec()` deadlines, not fixed frame counts, and returns false with the last condition available for diagnostics.
- [ ] Reuse the proven patterns in `TestEventPopup`, `TestLocationEventFlow`, and `TestOverworldMapTab`; do not add screenshot comparison to this helper.

#### 4.2 Convert primary actions, not every component assertion

- [ ] Use real clicks/actions for the primary and close/cancel paths in `TestCharacterTab`, `TestInventoryTab`, `TestQuestsTab`, `TestVendorUI`, `TestUserSettings`, `TestSaveSlots`, `TestSupplyHUD`, and `TestShootoutUI`.
- [ ] Retain direct `pressed.emit()`/handler calls only for focused component logic where hit-testing is explicitly covered elsewhere.
- [ ] Add disabled-button rejection and background-input blocking checks to each major modal. Assert input consumption where the UI contract depends on it.
- [ ] Add modal focus restoration and keyboard/controller traversal for Vendor, Settings, Save Slots, EventPopup overlays, and Supply/Camp screens; extend the existing Journal focus tests rather than duplicating their setup.
- [ ] Replace deep-path-only access to primary controls with semantic lookup or stable test ids in production scenes where necessary. Do not rename nodes solely for tests without updating scene consumers.
- [ ] For fake-provider tabs, add one production-snapshot/command case through `TestJournal` proving command success refreshes the view. In `TestInventoryTab`, make fake successful equip/drop commands mutate the fake snapshot or explicitly test only feedback, not refresh.

#### 4.3 Strengthen layout without broad pixel testing

- [ ] Assert viewport containment and non-overlap for long Vendor rows, Settings, Save Slots, Trail status, Newspaper, and Quest Debug content.
- [ ] Replace exact wrapped-line count in `TestDialogLayout.gd` with content height, viewport containment, no clipping, and preservation of the full speaker name; reconcile its first-name-only comment with the actual full-name contract.
- [ ] Fix the Party-level containment check in `TestCharacterTab.gd:708` to assert the right edge stays within the tab/viewport.
- [ ] Keep the existing 640×360 headless reference. Add visual-golden work only as a separately approved follow-up for font rasterization, shaders, occlusion, and scaling; it is not required for this plan's completion.

**Exit:** every major modal has one genuine primary-input path, disabled/background input is rejected, focus is restored, and long content has meaningful layout assertions.

### Phase 5 — Deterministic waits, process bounds, and cleanup

**Status: implemented.** Scene/location wait helpers use millisecond deadlines, generated crossing timing no longer has a machine-sensitive upper bound, time-scale and generation seed overrides restore in cleanup, and `TestOverworldMapCli` spawns timed/logged children with preview outputs isolated under the test root. Remaining failures in the CLI `--check` fixture and Shootout focus staging are pre-existing content/scene issues.

- [ ] Replace polling frame limits in Prologue/Save/Location suites with `UiTestDriver.waitUntil()` or a domain-specific condition wait with a real deadline.
- [ ] `TestGeneratedLocationFlow.gd`: await fade/transition signals, assert configured duration/order, and use a generous hang timeout instead of a machine-sensitive `<= 3.5s` correctness bound.
- [ ] `TestSupplyHUD`, `TestHerbPicking`, `TestMusicPlayer`, and Shootout timing suites: retain only waits that observe an actual timing contract; use completion signals for setup and cleanup.
- [ ] Restore `Engine.time_scale` before every return and in outer cleanup for `TestHerbPicking` and `TestShootoutTurnTiming`; a failed probe must not leak scale into subsequent checks.
- [ ] `TestOverworldMapCli.gd`: replace blocking `OS.execute()` with spawned children, captured logs, and per-child timeout/kill behavior equivalent to `RunAll`; clean preview outputs under the test root and include them in mutation checks.
- [ ] `TestExpeditionLocations.gd`: reset `Locations.generationSeedOverride` to its prior value during cleanup rather than relying on process isolation.
- [ ] Add diagnostics containing seed, fixture id, operation, expected reason, and observed payload for seeded/malformed failures.

**Exit:** hangs have bounded failures, timing assertions describe real contracts, and failed tests leave no global state or generated artifacts behind.

### Phase 6 — Final verification and documentation

**Status: implemented.** Static audits found and removed the last tautological `_check(true)` in content lint; mutation spot-checks for damage fixture, slot path, inventory capacity, baseline version, and UI close route each failed their intended suite and were reverted. Committed baseline files remained unchanged. The clean unfiltered parallel run executed 132 tests in 301.6s with 116 passing and 16 existing failures recorded in [Testing](../Testing.md) and [Issues](../../../Issues.md).

- [ ] Run focused suites after each file group, then the unfiltered command:

```sh
godot --headless --path . --script res://Tests/RunAll.gd
```

- [ ] Perform targeted mutation checks without committing them: break a damage fixture, a slot path, an atomic refusal, a baseline value, and one UI input route; confirm the intended suite fails with a useful diagnostic.
- [ ] Verify missing/malformed baselines fail verification and only direct `--update-baseline` runs write them. Review every baseline diff separately.
- [ ] Grep for `_check(true)`, auto-write baseline branches, real `user://saves` cleanup, unguarded payload indexing after success checks, and direct production-path deletion; close remaining instances or document why they are outside the reviewed scope.
- [ ] Update `Testing.md` discovery/ownership/commands only where behavior changed. Record actual final results there, not anticipated counts in this plan.
- [ ] Update the review document only if a finding's status or a permanent testing rule changed. Product defects belong in `Docs/Issues.md` when found, not in test run history.

**Final exit:** all discovered suites pass, storage is isolated, baselines are deliberate, mechanics are decoupled from unrelated balance edits, and major UI paths use real input with meaningful state/layout assertions.

## 4. Per-phase validation map

| Phase | Minimum focused validation |
|---|---|
| 0 | `TestVendorNavigation`, `TestSaveGame`, `TestSaveSlots`, `TestSaveRestart`, `TestNewGameReset`, `TestSecretClaims`, `TestPrologueFlow`, `TestSupplyPersistence`; storage-path grep |
| 1 | `TestEncounterMetrics`, `TestLocationOverviewProjection`, `TestLocationOverviewDecoration`, `TestEventCatalog`, `TestEventOutcomes`, every repaired assertion's suite, `TestOverworldMapCli` |
| 2 | `TestActs`, `TestEffects`, `TestCylinders`, `TestEnemyAI`, `TestQuestRewards`, `TestInventory`, vendor/resource/quest/item-generation suites, `TestContentLint` |
| 3 | Character/Move-grant/Event/Animation/Encounter/Newspaper suites plus `TestSaveGame` and `RunAll -- @vendors`; verify the removed VendorPersistence suite is absent from the discovery summary |
| 4 | `RunAll -- @ui`, `TestEventPopup`, `TestLocationEventFlow`, `TestSupplyHUD`, `TestPokerPresentation`, `TestJournal` |
| 5 | All changed timing/CLI/generated-Location suites followed by unfiltered `RunAll` |
| 6 | Unfiltered `RunAll`, mutation spot-checks, baseline/storage greps, documentation review |

Use name-filter commands documented in [Testing](../Testing.md). Do not report an anticipated pass count; `RunAll` discovery and its actual exit code are authoritative.
