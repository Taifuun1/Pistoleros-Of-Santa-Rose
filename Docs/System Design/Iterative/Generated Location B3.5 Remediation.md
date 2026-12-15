# Generated Location B3.5 review findings and remediation plan

**Status: B3.5c-1..6 fixed 2026-12-14. The B3.5b production herb slice and the B5 player-driven herb loop are accepted by the completed remediation gates.** B3.5a/B3.5b code is present, Continue resolves the saved shared scene in-process and after restart, generated herb chunks validate required borders/arrivals and place physically traversable sources, Clean Cut results are fully validated against their generated source before one atomic commit, expedition areas stream out and rebuild correctly, completed/refused results remain readable until acknowledgement, and the canonical suite now executes the real-body entrance and stable-return checks. Phases 3–5 remain Phase E; this plan does not pull larger chunks, demand scheduling, worker post-processing, full two-cell clearance, decorative vegetation variety or the overview map into B3.5.

Review evidence came from production scenes and focused suites plus temporary headless probes, which were removed after use. Passing static-Location, WFC, Clean Cut domain, save-domain and Journal-map tests did not cover the failures below.

Related documents: [Generated Location Polish](Generated%20Location%20Polish.md), [Bank Robbery Implementation Plan](Bank%20Robbery%20Implementation%20Plan.md), [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md), [Testing](../Testing.md) and [Issues](../../Issues.md).

## B3.5c-1 — Restore expedition Continue through the saved descriptor — ✅ fixed 2026-12-14

**Severity: playable-loop blocker.**

### Finding

`Locations.getResumeContext()` supplies `location`, `playerPosition`, `generatedSessionId` and `currentChunk`, but no scene path. `SceneManager._resolveScenePath()` therefore formats the runtime id into `Location/Location Generation/Herb Trail 1-01/HerbTrail1-01.tscn`, which does not exist. The shared production scene is `Location/Location Generation/BankRobberyHerb/BankRobberyHerb.tscn`.

A direct `TestExpeditionLocations` run logged the failed load and still passed: `_abortTransition()` retained the original map and the test asserted its state instead of proving a new scene had loaded. A real Main Menu Continue would remain on the menu.

### Code-level fix

1. Keep one scene-path source of truth in the expedition descriptor; do not add a second independently saved resume field.
2. In `res://Nodes/Scene Manager/SceneManager.gd`, extend the `wfc_location` branch of `_resolveScenePath()`:
   - Prefer an explicit valid `context.scenePath`, preserving initial entry behavior.
   - Otherwise resolve the runtime Location id through `/root/TrailExpedition.getLocationDescriptor(locationId)` and use its `scene_path` when the expedition owns that id and `ResourceLoader.exists(scene_path)` succeeds.
   - Only static generated Locations may fall back to the existing `{location}/{file}.tscn` convention. An expedition descriptor with a missing path must fail closed rather than format the runtime id.
3. `SaveGame` already restores `expedition` before `SceneManager.continueGame()` resolves the resume scene; preserve that order. No save-format or `Locations` resume-schema change is needed.
4. In `res://Tests/TestExpeditionLocations.gd`, retain the pre-Continue map reference, transition through `main_menu`, and require `sceneManager.currentSceneKey == "wfc_location"`, a non-transitioning newly instantiated map, the recorded chunk/session and restored depletion. An identity assertion alone is insufficient without the production menu route.
5. Extend `TestSaveRestart`/`SaveRestartVerify` with an expedition-resume case whose fresh process actually calls Continue and instantiates the shared herb scene. Checking only serialized session metadata is not enough.

### Exit gate

A save made inside `Herb Trail 1-01` loads a new `BankRobberyHerb` scene after both an in-process Main Menu Continue and a real process restart. No runtime-id scene path is requested and no old scene can make the test false-green.

**Implementation evidence:** `SceneManager._resolveScenePath()` now resolves an expedition-owned runtime id through `TrailExpedition.getLocationDescriptor()` and fails closed for a missing descriptor scene. `TestExpeditionLocations` asserts the descriptor path, transitions through the production Main Menu, requires a different scene instance named `BankRobberyHerb`, and restores chunk/session/depletion. `TestSaveRestart`/`SaveRestartVerify` now instantiate a production `SceneManager` in the second process, invoke Continue, load the shared herb scene and assert its path, runtime id, chunk, session and depleted source. The restart suite also clears interrupted prior test slots before running.

## B3.5c-2 — Make every authored herb reachable with the current route pipeline — ✅ fixed 2026-12-14

**Severity: playable-loop blocker.** This is B3.5b reachability, not the deferred Phase E two-cell-clearance pass.

### Finding

`ChunkProcessor.addInteractables()` samples ground tiles without checking connectivity to a required border or spawn. A production-generation probe using session seed `3675151324` found all five herbs in `Herb Trail 1-01` chunk `(1,0)` outside the left-entrance ground component and all four herbs in chunk `(0,1)` outside the top-entrance component. Only 107 and 25 ground tiles respectively were reachable from those entrances.

`TestBankRobberyFlow` misses this because `_harvestChunk()` calls `map.requestHerbHarvest()` remotely and `_cross()` calls `requestChunkCrossing()` directly; no player travel or proximity activation is required.

### Code-level fix

1. Add a pure-data reachability helper under `res://Location/Location Generation/Chunk Generation/` for flood-fill/component queries over semantic ground tiles. Share its staggered gameplay-neighbor function with `res://Nodes/AStar/AStar.gd`, so validation and the route graph cannot drift. Do not use WFC's pattern-propagation neighbors.
2. After route carving and final ground transformations, before vegetation/interactable records are consumed:
   - Build the ground component from a required open-border anchor.
   - Require every other authored open-border halfway tile and every initial/crossing arrival anchor used by the chunk to belong to that component.
   - Pass the validated reachable set to `addInteractables()` and filter candidates through it, in addition to the existing ground, uniqueness and border-exclusion checks. Exclude initial and opposite-border arrival tiles as required by the interactable contract.
3. If the border graph is disconnected or too few reachable candidates remain for the authored minimum count, retry only deterministic post-processing with an explicit attempt seed derived from session/chunk/attempt. Keep the solved WFC grid and generation order stable. Use a bounded attempt count and surface `session id + chunk + attempt` through `push_error()` rather than silently placing inaccessible sources or accepting a broken border graph.
4. Keep blocking vegetation generation after route validation, or rerun component validation after vegetation records are finalized if command order changes. Do not implement the broader Phase E clearance brush or decorative archetypes here.
5. Add a seeded test that generates all three chunks for `Herb Trail 1-01` with seed `3675151324` and asserts every required border, arrival and herb belongs to one component. Sweep a documented set of departure seeds across all three definitions and include restart-shaped reconstruction to prove identical reachable source ids.
6. Change `TestBankRobberyFlow` so at least one complete herb Location is traversed with the real player body and herbs are activated through `HerbInteractable.activate()`/the interaction director while nearby. Remote command calls may remain only in domain tests.

### Exit gate

The recorded failing seed and seeded sweep have no inaccessible herb or required border. A player can walk into every chunk and harvest through the real proximity path; tests cannot pass by remotely harvesting an unreachable node.

**Implementation evidence:** `ChunkReachability` now shares the staggered gameplay adjacency with `AStar`, validates border/arrival/source components, and provides deterministic paths. `ChunkProcessor` records safe arrivals, filters interactables through the reachable component, carves transformed border openings to ground and grows missing herb capacity. Route processing uses ground-only paths and keeps every tree collider active. Tree collision preserves the original neighboring-cell point cloud, translated by half an isometric X tile-axis vector and half a tile height downward so the hull is centered on the recorded tile's ground surface; there are no route-specific shapes or clearance flags. The old broad pass that disabled colliders within two tiles of every reachable ground tile was removed after it left 505 of 596 expedition trees without collision. `LocationGeneration` retries post-processing with purpose-scoped attempt RNGs (maximum four) and surfaces a test-visible error after exhaustion. Herb definitions opt into capacity enforcement with `ensureInteractableCapacity`. `TestHerbReachability` covers the recorded departure seed, six definition/seed cases and deterministic source reconstruction; `TestExpeditionLocations` validates the production seed and generated-tree placement; ground-aligned collision and herb collection were verified manually after removing the narrow collision-box probes. `TestBankRobberyFlow` now walks and activates every herb with the real player; `TestChunkReachability` covers adjacency, components, arrivals and validation. The Clearwater scene fixture was intentionally re-recorded for the reachability-filtered placements and border carving.

## B3.5c-3 — Validate the complete herb result before one atomic commit — ✅ fixed 2026-12-14

**Severity: required economy/coherence fix.**

### Finding

`TrailExpedition.commitHerbHarvest(locationId, sourceId, questId, amount)` checks only a nonempty, unharvested string and a positive amount. A direct probe committed `completely_unauthored_source` for `999999` units and queued that full amount. It does not prove the source exists or that the amount came from Clean Cut. Existing domain tests use a fabricated source with no generated chunk record, so they encode the same faulty assumption.

### Code-level fix

1. Replace the scalar argument list with one command accepting the complete Clean Cut result: `commitHerbHarvest(locationId: String, result: Dictionary)`. Keep this as the only herb-specific loot/depletion path; do not add a parallel `recordLoot()` route.
2. Validate all inputs before mutation:
   - The expedition and Trail gate are active, `locationId` belongs to the expedition, and `result.questId` matches its quest.
   - `result.sessionId` equals the owning session's `instanceId`.
   - `sourceId`, `herbId`, `quality`, `quantity` and `resultSeed` have the contract types; quality is within `0..maximumQualityBonus`.
   - The source exists in that session's regenerated runtime chunk records, has type `Herbs`, and its recorded chunk/tile and session prefix agree with its stable id.
   - `herbId` resolves through `HerbData`, the source record names the same definition, `resultSeed` equals the deterministic source seed, and `quantity == baseYield + quality` within the authored bound.
3. Add an explicit herb id to the three definitions' herb-table entries (for example `definitionId: "golden_alexander"`). `ChunkProcessor.addInteractables()` should record that id instead of using the display name as a substitute. Legacy non-herb interactables keep their existing fallback.
4. Add a `GeneratedLocationSession` read-only source lookup over runtime chunk records for the owner. The current Location generates its chunk before launching Clean Cut, so this does not serialize tile grids or require a second source registry.
5. Only after validation, call `markHarvested()` and append the quest-tagged pending loot in the same synchronous command. A duplicate of an otherwise matching result returns `already_harvested`; every rejection leaves pending loot and depletion unchanged.
6. Update `LocationMapBase._onHerbHarvestFinished()` to pass the complete result. Rewrite `TestTrailExpedition` fixtures around a real recorded source and add rejection cases for unknown sources, wrong session/location/quest/herb/seed, invalid quality, quantity mismatch, zero and excessive quantities, duplicates and Off-Trail calls.

### Exit gate

Only a real, unharvested generated source with a matching bounded result can commit once. The `999999`/unknown-source probe and every malformed-result case grant nothing and leave the source available; legitimate cancellation, success, duplicate and restart behavior remains intact.

**Implementation evidence:** `TrailExpedition.commitHerbHarvest(locationId, result)` now consumes the exact seven-field Clean Cut result. `_validatedHerbResult()` checks exact keys/types, runtime/session/quest identity, stable source parsing, the generated source record, herb id and definition, deterministic source seed, quality bounds and `baseYield + quality` before depletion or loot. `GeneratedLocationSession.findInteractable()` supplies read-only runtime source metadata; generated records carry the authored `herbId`; `HerbData.sourceSeed()` is shared by the map, owner and tests. `TestTrailExpedition` now builds a real source record and rejects unknown/wrong-session/wrong-quest/mismatched-herb/unknown-herb/wrong-seed/excessive-quality/quantity/type/extra-key/empty-source cases before one successful commit and duplicate. `TestExpeditionLocations` replays the exact accepted result; `TestHerbPicking` verifies source identity and track seed.

## B3.5c-4 — Complete stream-out/stream-in expedition area reconciliation — ✅ fixed 2026-12-14

**Severity: required lifecycle fix.**

### Finding

`Overworld.reconcileExpeditionLocations()` puts every descriptor id in `wanted`, even when its anchor is outside the kept chunks, and removes an area only when its id leaves the expedition. `removeFarawayObjects()` deliberately skips these areas. Consequently, areas never stream out; they remain until Trail end despite the function's stream-lifecycle contract.

### Code-level fix

1. Build `wanted` only from descriptors whose `anchor_chunk` is in the current kept set and whose anchor data is valid. Use the same `OverworldChunkStreamCache.isKept()` decision for spawning and removal.
2. Remove existing `expedition_locations` that are unwanted, then create missing wanted areas. Detach an obsolete area before `queue_free()` so substring-based `isOverworldObjectLoaded()` cannot suppress its same-frame replacement.
3. Store the descriptor (or a canonical descriptor signature) as area metadata. If a reseed/import keeps the same runtime Location id but changes session, anchor or scene path, rebuild that area instead of retaining old geometry and an old `body_entered` binding.
4. Keep `removeFarawayObjects()` delegating expedition areas to `reconcileExpeditionLocations()`. Reconcile after chunk membership changes, completed chunk loads, Overworld initialization and `expeditionChanged`, preserving the temporary Journal markers as descriptor-only projections.
5. Extend `TestExpeditionLocations` to move outside the kept set and back: assert stream-out removal, one correctly anchored area per descriptor after return, no duplicates, updated same-id reseed geometry and complete Trail-end removal. Keep the existing direct-cleanup assertion as proof that reconciliation, not generic cleanup, owns these nodes.

### Implementation evidence

`Overworld.reconcileExpeditionLocations()` now builds `wanted` only from valid descriptors whose typed anchor chunk passes the same `OverworldChunkStreamCache.isKept()` test used for spawning. Every area carries its descriptor plus a canonical signature covering runtime id, definition, input set, session, anchor chunk/tile and scene path. Existing areas with no wanted signature, a streamed-out anchor or a changed signature are detached and queued for deletion before missing wanted areas are created, so same-name replacements are immediate and unique. `removeFarawayObjects()` still delegates dynamic areas to reconciliation, which runs on Overworld init, chunk membership changes, completed chunk loads and `expeditionChanged`.

`TestExpeditionLocations` moves the real Overworld player to chunk `8#14`, asserts all three areas stream out, returns to `8#17`, and proves three new correctly anchored areas with no duplicates. It then imports a changed same-id descriptor anchor and proves the old area is detached/freed and the replacement appears once at the new anchor. Trail end still removes all dynamic areas.

### Exit gate

Every visible expedition area corresponds to an active descriptor in a kept chunk, leaving and returning reconstructs it exactly once, and no stale area survives reseed or Trail end.

## B3.5c-5 — Hold Clean Cut's result for player acknowledgement — ✅ fixed 2026-12-14

**Severity: required presentation/feedback fix.**

### Finding

`HerbPicking._finish()` writes the quality/quantity labels and immediately emits `finished`. `LocationMapBase._onHerbHarvestFinished()` immediately closes the overlay, so the specified result panel cannot be read. Current tests inspect only the emitted dictionary.

### Code-level fix

1. Keep `finished(result)` as the one economy-result emission. Do not delay the harvest command or emit it again on dismissal.
2. After the map accepts/commits the result, leave the overlay open in a non-playing result state. Show the herb display name, quality, quantity and an `INTERACT to continue` prompt; keep the player paused until dismissal. Refused results leave the plant available and may show a short refusal before returning control.
3. Add a separate one-shot `closed`/`resultDismissed` signal for `INTERACT`, mouse confirmation and `ui_cancel` after completion. Only that signal calls `_closeHarvestOverlay()`. Pre-completion cancellation continues to use `cancelled` and consumes nothing.
4. Ensure Journal activation and border/chunk transitions remain blocked while the result is modal, consistent with the existing harvest-overlay lock.
5. Extend `TestHerbPicking` and `TestExpeditionLocations` to prove the result remains visible after the single commit, displays the bounded values, blocks movement, and closes exactly once through the real confirmation input before unpausing. Retain cancellation-before-completion coverage.

### Implementation evidence

Clean Cut's `finished(result)` remains the only economy-result emission. The owner commits once, then calls `presentResult(outcome)` or `presentRefusal(reason)` to move the overlay into a held, non-playing result state that shows the harvested herb, bounded quality/quantity or a refusal, and `INTERACT to continue`. `resultDismissed` is a separate one-shot signal triggered by INTERACT, left click or `ui_cancel`; only that signal closes the overlay and unpauses the player. Pre-completion cancellation still emits `cancelled` and consumes nothing.

`LocationMapBase` keeps `_harvestOverlay` and the player pause active until dismissal, and exposes `blocksJournal()`; `SceneManager.canOpenJournal()` honours it. Border crossings remain blocked by the paused player. `TestHerbPicking` covers accepted, refused, repeated, INTERACT, mouse, `ui_cancel` and cancellation paths. `TestExpeditionLocations` proves the production result stays readable after the single commit, blocks movement/crossing/Journal, closes exactly once through confirmation, restores control and grants nothing again. `TestBankRobberyFlow` acknowledges every held result before continuing.

### Exit gate

A completed cut commits once, removes the plant once and presents readable results until the player acknowledges them. Dismissal never grants again; cancellation still grants nothing.

## B3.5c-6 — Execute the entrance and return regression checks the docs claim — ✅ fixed 2026-12-14

**Severity: test-coverage fix; no product defect was reproduced in these two probes.**

### Finding

`TestExpeditionLocations._probeEntranceOverlap()` is never called, despite the documented real-body overlap coverage. The exact-return section finishes without a post-return physics settle, so it does not gate automatic re-entry. Manual invocation of the overlap helper passed, and an additional 30-physics-frame return probe remained on the Overworld.

### Code-level fix

1. Call `_probeEntranceOverlap(newDescriptors[0])` in `_run()` before entering that descriptor. Preserve its temporary signal disconnection/restoration so the geometry probe cannot trigger a scene change.
2. After `_leaveThroughExit()`, await a fixed set of physics frames and assert the scene is still `overworld`, the player is still present at the expected entrance and no new generated map was created.
3. Assert the marker texture, z-index/visibility and both authored/body-offset diamonds on every active descriptor, not only the first, while keeping the real-body overlap probe focused.
4. Update `Docs/System Design/Testing.md` only when these calls execute in the canonical scene suite. Do not describe helper definitions as executed coverage.

### Implementation evidence

`TestExpeditionLocations` now calls `_probeEntranceOverlap()` before entry, temporarily disconnecting and restoring the entrance signal and entry-arm state. A shared geometry predicate checks every active descriptor's herb texture, visibility, z-order, authored tile diamond and player-body diamond; `ConvexPolygonShape2D` legitimately stores five points for the four-corner quad.

After the explicit exit, the suite waits 30 physics frames and proves the Overworld remains active, the generated Location stays closed, the player remains in the expected entrance chunk at the exact tile, and every active entrance geometry is restored. The return entrance is disarmed until the player leaves, then re-arms. The canonical run also reproduced automatic re-entry immediately after returning; `entry_armed` now prevents a newly created entrance under the player from firing until `body_exited`, while entrances created away from the player arm after two physics frames.

### Exit gate

The canonical `TestExpeditionLocations` run executes the real-body overlap checks and proves the exact Overworld return remains stable after physics settles.

## Implementation order and verification

Land the fixes in small commits with their tests and documentation:

1. ✅ **B3.5c-1:** truthful Continue tests plus descriptor-based scene resolution.
2. ✅ **B3.5c-2:** shared reachability validation, deterministic placement/retry and the recorded-seed regression.
3. ✅ **B3.5c-3:** full-result validation and malformed-command coverage.
4. ✅ **B3.5c-4:** stream lifecycle and same-id reseed coverage.
5. ✅ **B3.5c-5:** result acknowledgement flow.
6. ✅ **B3.5c-6:** activate the remaining regression checks with their owning changes rather than leaving them for an unscheduled cleanup.

Run the affected suites separately, without parallel Godot invocations:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Herb
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- SaveRestart
godot --headless --path . --script res://Tests/RunAll.gd -- OverworldMapTab
godot --headless --path . --script res://Tests/RunAll.gd -- BankRobberyFlow
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

Also run `WFCIntegrationTest` after any generation-order change and re-record baselines only for a reviewed deterministic-output change. The unfiltered `RunAll` remains the merge gate. Complete the 640×360 manual pass for real herb traversal, Clean Cut result acknowledgement, Continue, stream-out/stream-in and stable Overworld return.

When a fix lands, update this plan, [Generated Location Polish](Generated%20Location%20Polish.md), [Testing](../Testing.md), [Implementation Gaps](Implementation%20Gaps.md), [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md) and [Issues](../../Issues.md). B3.5c-1..6 are complete; the B3.5b and B5 acceptance claims are restored on the canonical suites.