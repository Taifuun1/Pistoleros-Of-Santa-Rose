# Testing

This document describes how the project is tested, what the current suites cover, and which gaps remain. It is a maintenance reference, not a record of individual run results. CI on the current revision is authoritative for the complete suite; open product failures belong in [Issues](../Issues.md).

## Running tests

Import resources before the first headless run:

```sh
godot --headless --path . --import
```

Run the complete automated suite with:

```sh
godot --headless --path . --script res://Tests/RunAll.gd
```

Run a central test directly:

```sh
godot --headless --path . --script res://Tests/TestQuests.gd
godot --headless --path . res://Tests/TestEncounterFlow.tscn
```

Run a focused subset through the runner:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- Music
godot --headless --path . --script res://Tests/RunAll.gd -- @combat Targeting
```

Plain name fragments are case-insensitive and ANDed. Named bundles are ORed, and a plain fragment still narrows a bundle selection. The current bundles are `@animations`, `@combat`, `@overworld`, `@vendors`, `@progression` and `@ui`; [README](../../README.md#development) lists the supported command forms. During maintenance, run only suites affected by the change. The unfiltered command remains the CI and merge gate.

## Discovery and automation contract

`Tests/RunAll.gd` runs every central test in an isolated Godot child process. This is required because script tests take ownership of the main loop and scene tests need the project tree and autoloads.

- `Tests/Test*.gd` runs through `--script`.
- `Tests/Test*.tscn` runs as a scene.
- When a test has both forms, only the scene runs. Scene invocation is canonical because it loads the project autoloads.
- `EXTRA_SCENE_TESTS` adds in-tree tests that return meaningful exit codes. It includes `WFCSolverTest`, `WFCIntegrationTest`, `ClearwaterGroveSceneTest`, `RobbingTest`, `PokerHandTest`, `PokerFlowTest` and `SceneManagerTest`.
- Each child's output is captured under the project's user-data directory in `runall/<Test>.log`, echoed after completion, and then removed on a best-effort basis.
- A test that exceeds its script or scene timeout is killed and counted as a failure.
- `RunAll` exits nonzero when any discovered test fails or times out.

`Tests/SaveRestartVerify.tscn` and `Tests/PrologueResumeVerify.tscn` are deliberately not named `Test*`. They are second-process verifiers launched with prepared save state by `TestSaveRestart` and `TestPrologueFlow`, so the runner must not execute them independently.

Automated in-tree tests return nonzero when they fail. The unregistered scenes listed below remain manual or interactive and therefore do not gate `RunAll` or CI.

## Coverage by subsystem

The central suite contains 72 `Test*.gd` files. This table is the quick ownership map; suite names are listed rather than duplicating their assertion details.

| Subsystem | Suites | Primary coverage |
|---|---|---|
| Combat rules | `TestTurnOrder`, `TestTargeting`, `TestActs`, `TestDamage`, `TestCylinders`, `TestEffects`, `TestRodeos`, `TestEnemyAI`, `TestEncounters`, `TestMoveGrants` | Initiative, positions and squeeze movement, act legality/costs, damage and cylinders, effects, Rodeos, enemy scoring, encounter definitions and Move grants. |
| Combat scenes | `TestEncounterFlow`, `TestEncounterMetrics`, `TestShootoutTurnTiming`, `TestShootoutLoot`, `TestMultiTargetFlow`, `TestShootoutUI`, `TestShootoutFocus`, `TestAnimationSequencer`, `TestMoveGrantFlow` | Launch/return routing, seeded measurement, turn timing, loot acknowledgment, target sets, act UI, focus motion and animation sequencing. |
| Party, inventory and equipment | `TestInjury`, `TestLoot`, `TestInventory`, `TestBeltOwnership`, `TestEquipmentStats`, `TestItemGeneration`, `TestCharacterSheet`, `TestTrailState`, `TestVamooseFlow` | Injury lifecycle, loot, inventory atomicity, belt reservations, stat projection, item generation, character data, Trail gates and retreat routing. |
| Economy, vendors and secrets | `TestVendors`, `TestVendorStock`, `TestVendorData`, `TestVendorContent`, `TestVendorUI`, `TestVendorNavigation`, `TestVendorPersistence`, `TestNewspaper`, `TestDiscovery`, `TestSecretClaims` | Transactions, deterministic stock, authored content, vendor UI/navigation, save coordination, newspaper reports, map reveals and secret claims. |
| Quests, narrative and persistence | `TestQuests`, `TestQuestsTab`, `TestQuestTriggers`, `TestTrailExpedition`, `TestBankRobberyContent`, `TestPrologueFlow`, `TestCutsceneState`, `TestSaveGame`, `TestSaveRestart`, `TestSaveSlots`, `TestLocationResume`, `TestNewGameReset` | Quest definitions/progress, Journal projection and multi-row Next rendering, the quest fund and Trail Return, authored rewards, the Bank Robbery cutscene/Location/encounter content contract, cutscene triggers, the production prologue, cutscene state, save audit/migration, restart/slots/resume and New Game reset. |
| Overworld and Locations | `TestZoneCatalog`, `TestOverworldEvents`, `TestOverworldLocations`, `TestOverworldChunkStream`, `TestOverworldMapCli`, `TestOverworldMapGeneration`, `TestOverworldMapProjection`, `TestTownExit`, `TestHouse`, `TestOutdoorObject` | Zone data, event dispatch, Location placement, chunk-stream bookkeeping, map generation/projection, town exits and shared world-object behavior. |
| Journal, UI, input and audio | `TestJournal`, `TestInventoryTab`, `TestCharacterTab`, `TestOverworldMapTab`, `TestUserSettings`, `TestInputMap`, `TestMusicPlayer` | Shell/tab lifecycle, focus and controller flows, item/character/map presentation, settings, bindings and music decisions. |
| Animation and small presentation nodes | `TestActorAnimations`, `TestActorShadow`, `TestDamageNumber`, `TestHPIndicator` | Registry-built animations, shadows, damage popups and world-space HP bars. |
| Content validation | `TestContentLint` | Cross-content ids, references, Zone names, Trail gates, quest data, cutscene schemas and broken-fixture rejection. |

## In-tree tests

Tests outside `Tests/` are either discovered through `EXTRA_SCENE_TESTS`, run manually, or operate as interactive tools.

| Test | Automated | Purpose |
|---|---|---|
| `Location/Location Generation/Test/WFCSolverTest.tscn` | Yes | Solver correctness on synthetic inputs. |
| `Location/Location Generation/Test/WFCIntegrationTest.tscn` | Yes | Solver integration with real Location inputs. |
| `Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn` | Yes | End-to-end generation of a production Location. |
| `Minigames/Gold Rush/Test/RobbingTest.tscn` | Yes | Simulated Robbing minigame flow, scoring and completion. |
| `Minigames/Poker/Test/PokerHandTest.tscn` | Yes | Hand ranking and comparison. |
| `Minigames/Poker/Test/PokerFlowTest.tscn` | Yes | Multi-game flow and money conservation. |
| `Nodes/Scene Manager/Test/SceneManagerTest.tscn` | Yes | Scene switching, transition guard, fade state and the Overworld position provider. |
| `Location/Locations/Test/VendorNavigationTest.tscn` | No | Vendor navigation scenario. |
| `Game/Test/*.tscn` and `Location/Test/AnimationTest.tscn` | No | Manual movement, scene-warp and animation sandboxes. |
| `Nodes/Item Stats/Test/ItemGenerationTest.tscn` | No | Interactive item-roller tool; not an assertion suite. |

## Current gaps

These are coverage gaps, not product requirements. Confirm a gap is still open before starting work on it.

1. **Overworld scene orchestration.** `TestOverworldChunkStream` covers the cache, queue, eviction and unload decisions. The background parse round trip, retry behavior and `Overworld.gd` crossing/adjacency orchestration still lack scene-level regression coverage.
2. **Remaining event behavior.** `TestOverworldEvents` covers injected-RNG cadence, the active-event lock, Zone-pool mapping and enabled outcome execution; `TestEncounterFlow` covers production encounter dispatch. Distance/cooldown gating through event closure and the unimplemented outcome kinds still need coverage when they become supported.
3. **Cutscene interpreter breadth.** Quest/party shots and the production prologue have focused coverage through `TestQuestTriggers`, `TestContentLint` and `TestPrologueFlow`. General waits, music hooks, fade handshakes and full asset existence checks remain partial or manual.
4. **Bear Hunt.** `Minigames/Bear Hunt/` has no automated scoring or completion suite. `RobbingTest` is the closest existing pattern for a headless minigame simulation.
5. **Location-generation glue and production herb flow.** WFC and one production Location are covered, but layout/processor ordering, chunk hand-off and all authored generation definitions do not have a data-driven suite. Generated sessions, safe transitions/camera/exit, generated resume readiness, persistent herbs, Clean Cut and production expedition Overworld lifecycle remain unimplemented; their planned suites and phase ownership are listed below rather than counted as current coverage.
6. **Shootout scene seams.** Rule-level combat is well covered. Act-step selection, reposition bookkeeping, outcome mapping, flavor-name uniqueness and stale hover-state guards remain candidates for focused scene tests.
7. **Small UI and node behavior.** Dialog, popup, tooltip and rich-text wrappers, item-number display and several small nodes have limited or no smoke coverage. Prefer small instantiate/setup checks over visual assertions.
8. **Progression and economy.** Quest rewards, the separate quest fund and the Trail expedition/Trail Return conversion are implemented and covered. Level/rarity projection, loot-band selection and unified minigame wealth remain unimplemented, so their eventual contracts have no behavioral tests yet.
9. **Asset-reference lint.** Content lint covers content schemas and references, but not every `MusicData` track, animation path and hit-frame index.

## Planned generated-Location and herb-trail coverage

These suites belong to the scheduled work in [Generated Location Polish](Generated%20Location%20Polish.md); their names here do not claim that the suites or features already exist.

| Workstream | Planned suites | Required proof |
|---|---|---|
| B3.5a — generated-Location foundation | `TestGeneratedLocationSession`, `TestGeneratedLocationFlow`, extensions to `TestSaveGame`, `TestSaveRestart`, `TestLocationResume` and `ClearwaterGroveSceneTest` | Deterministic session/chunk reconstruction independent of generation order, persisted discovery/depletion, deferred initialization, checkpoint readiness, repeated safe crossings, camera limits, explicit Overworld return and real-restart resume. |
| B3.5b — production herb trail | `TestHerbPicking`, `TestExpeditionLocations`, extensions to `TestTrailExpedition`, `TestBankRobberyContent`, `TestContentLint` and the restart suites | Clean Cut timing/results/cancellation, persistent source depletion, atomic duplicate-safe harvest commits, three shared-input expedition Locations, departure seeding, stream-safe Overworld spawn/despawn, exact return, fresh expeditions and the complete fund/Trail Return/join flow. |
| Phase E — generation scaling and content | `TestChunkPostProcessor`, further WFC integration/scene benchmarks | Explicit-dimension bounds at 24×48 and 32×64, worker-safe post-processing, demand scheduling, route clearance/reachability, deterministic vegetation and reviewed timing baselines. |
| Phase E — overview map | `TestLocationOverviewMap`, `TestInputMap` extensions | Discovery-only topology, deterministic projection, fit/center behavior, modal input blocking and 640×360 smoke coverage. |

Run only the affected suites during each implementation stage. Useful focused selections once those suites exist are:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Herb
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- LocationOverview
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

The unfiltered `RunAll` remains the CI/merge gate rather than a required redundant run for every focused change.

## Manual and intentionally untested areas

- Shader and reveal presentation, outline effects and visual composition require a real renderer and manual review.
- Controller feel and focus traversal require physical-device acceptance; `TestInputMap` verifies binding definitions, not hardware behavior.
- The 640×360 layout is checked in several scene tests, but final readability and overlap review remains manual.
- Interactive tools and sandboxes listed above are not part of CI.
- Balance conclusions come from seeded measurements and authored fixtures; they are not a guarantee of player-facing difficulty.

## Run status and known failures

This document does not retain cumulative pass counts or commit-specific run logs. Check CI for the current complete-suite result and [Issues](../Issues.md) for tracked failures. When a focused local run exposes a new failure, retain its command and distinguishing output in the issue rather than adding another historical snapshot here.
