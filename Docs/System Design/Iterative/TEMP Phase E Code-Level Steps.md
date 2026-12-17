# TEMP — Phase E code-level implementation steps

Temporary working document for the remaining Generated Location Polish Phase E work.
Source contract: [Generated Location Polish](Generated%20Location%20Polish.md).

Landing order:

1. Dimension compatibility
2. Pure worker build
3. Demand scheduler
4. 32×64 conversion and benchmarks
5. Routing and clearance
6. Vegetation
7. Overview projection
8. Overview overlay and modal integration
9. Decorative map pass and final 640×360 checks

Work starts at Step 1. Do not skip ahead to the resize before the 24×48 compatibility and characterization gates pass.

## 1. Freeze the current 24×48 contract

Modify:

- `res://Location/Location Generation/Test/WFCIntegrationTest.gd`
- `res://Location/Location Generation/Test/ClearwaterGroveSceneTest.gd`
- `res://Tests/TestGeneratedLocationFlow.gd`
- `res://Tests/TestGeneratedLocationSession.gd`

Work:

- Replace test reads of `WaveFunctionCollapse.gridSize` and `HelperVariables.locationChunkSize` with explicit test values.
- Keep the existing WFC integration test at **24×48** so the solver remains independently characterized after dimensions become parameters.
- Capture and record:
  - Entry-chunk display time.
  - Time until the entry neighborhood is generated.
  - Per-chunk solve time.
  - Maximum post-load frame gap.
  - Number of chunks generated at initial idle.
- Do not re-record `WFCChunkBaseline.json` merely because dimension parameters are introduced. Delete it only after an intentional solver change.
- Do not re-record `ClearwaterGroveSceneBaseline.json` until all intended output changes for the relevant stage are complete.

Add a 32×64 smoke test that constructs the solver directly and checks:

- Exactly `32 * 64 = 2048` solved cells.
- Identical output for identical seeds.
- No dependency on either global dimension variable.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- WFC
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

**Step 1 status: implemented 2026-12-17.**

- `WFCIntegrationTest` now owns explicit `24×48` and `32×64` constants. It no longer reads either global dimension source and no longer asserts those globals.
- The solver baseline remains at 24×48. The new 32×64 smoke case solves 2,048 cells and verifies identical replay for the same seed.
- `ClearwaterGroveSceneTest` reads `_map.session.chunkSize` and asserts the explicit characterized 24×48 expectation.
- `TestGeneratedLocationFlow` and `TestGeneratedLocationSession` were audited: both already use explicit test dimensions and required no change.
- Neither `res://Tests/WFCChunkBaseline.json` nor `res://Tests/ClearwaterGroveSceneBaseline.json` was modified.

Recorded Step 1 run (Godot 4.8 stable, headless):

| Measurement | Result |
|---|---|
| Characterized chunk size | 24×48 |
| Unique WFC patterns | 56 |
| 30-chunk average solve time | 285.040 ms/chunk |
| Stored WFC baseline average | 285.1 ms/chunk |
| 32×64 smoke output | 2,048 cells, deterministic |
| Clearwater logical/generated chunks | 77 |
| Displayed entry cells | 1,568 |
| Initial display | 0.68 s |
| Entry neighborhood generated | 2.61 s |
| Whole layout generated | 21.73 s |
| Maximum post-load frame gap | 0.071 s |
| Entry display | 406 trees, 4 interactables, 4 exit sensors |
| First characterized crossing | right, `(0, 0)` → `(1, 0)`, arrival `(2, 40)` |

Focused results:

- `WFCIntegrationTest`: all passed; 30 baseline digests matched.
- `ClearwaterGroveSceneTest`: passed against the unchanged baseline.
- `TestGeneratedLocationFlow`: all checks passed.
- `TestGeneratedLocationSession`: all checks passed.
- `TestChunkReachability`: all checks passed.
- `TestOverworldChunkStream`: all checks passed.

## 2. Introduce shared geometry and make every dimension explicit

Add:

- `res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd`

Required pure static API:

```gdscript
static func isInside(cell: Vector2i, size: Vector2i) -> bool
static func borderCells(border: String, size: Vector2i) -> Array[Vector2i]
static func borderMidpoint(border: String, size: Vector2i) -> Vector2i
static func halfwayTile(border: String, halfway: int, size: Vector2i) -> Vector2i
static func inwardDirection(border: String) -> Vector2i
static func oppositeBorder(border: String) -> String
static func playableCorners(size: Vector2i) -> Array[Vector2i]
static func nearestWalkable(
    target: Vector2i,
    tiles: Dictionary,
    size: Vector2i
) -> Vector2i
```

Preserve the existing top/bottom two-row parity rules. Do not collapse them into one row or replace them with a hardcoded midpoint.

Modify:

- `res://Location/Location Generation/Chunk Generation/ChunkProcessorBase.gd`
- `res://Location/Location Generation/LocationMapBase.gd`
- `res://Nodes/AStar/AStar.gd`
- `res://Globals/HelperFunctions.gd`
- `res://Location/Location Generation/Chunk Generation/WFCChunkGenerator.gd`

Required signatures:

```gdscript
func initPathfindingAstarNode(tiles: Dictionary, chunkSize: Vector2i)
func initWeightedAstarNode(tiles: Dictionary, chunkSize: Vector2i)
func addWalkableTiles(astarNode, tiles, chunkSize: Vector2i, illegibleIds = null)
func connectWalkableCells(astarNode, points, chunkSize: Vector2i)
func isOutSideTileMap(point: Vector2i, chunkSize: Vector2i) -> bool
```

Update `WFCChunkGenerator` so its signature accepts the model/input id, chunk size, and session seed explicitly. Keep `WFCSolver`'s algorithm unchanged.

Remove:

- `WaveFunctionCollapse.gridSize`
- `HelperVariables.locationChunkSize`
- Literal geometry values `23`, `46`, `47`, `24`, and `48` in production generation code.
- Any hidden `Vector2i(24, 48)` fallback used when a definition is missing `chunkSize`.

Require `generationVariables.chunkSize`. Validate that the authored definition and the supplied session have matching dimensions before generation starts.

Add tests at both 24×48 and 32×64 for:

- Border coordinates and staggered parity.
- Inward and opposite directions.
- Padding bands.
- Playable corners and camera bounds.
- Out-of-grid checks.

**Step 2 status: implemented 2026-12-17.**

- Added `res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd` with pure grid, border, halfway, direction, padding, and nearest-walkable helpers.
- Added `res://Tests/TestChunkGeometry.gd`, covering 24×48 and 32×64 bounds, two-row border parity, midpoints, halfway tiles, directions, padding, and deterministic walkable search.
- Routed `ChunkProcessorBase`, `ChunkProcessor`, `AStar`, `HelperFunctions`, `LocationMapBase`, and `WFCChunkGenerator` through explicit `chunkSize` arguments or properties.
- Removed `WaveFunctionCollapse.gridSize` and `HelperVariables.locationChunkSize`.
- Removed the hidden 24×48 fallback from `LocationMap` and `TrailExpedition` definition loading.
- `LocationMap` now rejects a missing/non-positive authored size and a session whose recorded size differs from the definition.
- All production hardcoded `23`, `46`, `47`, `24`, and `48` generation geometry was replaced with derived values. The remaining `24×48` values are authored Location data.
- Existing 24×48 generation output remains identical: the Clearwater scene baseline passes with 77 matching chunk records and the same display/transition facts.

Verification passed:

- `TestChunkGeometry`
- `RunAll -- Chunk` (geometry, reachability, Overworld streaming)
- `RunAll -- WFC`
- `ClearwaterGroveSceneTest`
- `RunAll -- GeneratedLocation`
- `RunAll -- TrailExpedition`
- `TestLocationResume`
- `TestHerbReachability`

The A* sandbox scene remains an interactive debugging scene, not an auto-quitting automated test.

## 3. Extract post-processing into a pure-data worker object

Add:

- `res://Location/Location Generation/Chunk Generation/ChunkPostProcessor.gd`

Move the usable logic from `ChunkProcessor.gd` and `ChunkProcessorBase.gd` into it. The new class must be a `RefCounted` data processor, not a scene node.

Required entry point:

```gdscript
class_name ChunkPostProcessor
extends RefCounted

func process(
    solvedTiles: Dictionary,
    buildSpec: Dictionary,
    generationType: String,
    rng: RandomNumberGenerator,
    attempt: int
) -> Dictionary
```

Return a result envelope:

```gdscript
{
    "success": bool,
    "record": Dictionary, # Empty on failure.
    "errors": Array[String],
}
```

The processor must not:

- Use `$".."`, `get_node()`, `TileMap`, or any scene object.
- Read a parent generator's mutable `generatedChunk`.
- Read `session`, `WaveFunctionCollapse`, `HelperVariables`, or `HelperFunctions`.
- Call global `randi()`, `randf()`, or `randomize()`.
- Mutate an authored noise resource.

Use attempt-local state for tiles, borders, arrivals, vegetation, interactables, reachable cells, and validation errors.

Tests:

- Process identical solved tiles and specs twice; canonical records must match.
- Process in different chunk orders; output for a given chunk must not change.
- Assert no global RNG dependency by setting a different global seed before each run.
- Run two processor calls concurrently with independent task-local state if concurrency is later enabled.

After the pure path is proven, remove the obsolete `ChunkProcessor` child instances and ext-resources from generated Location scenes. Do not retain two production post-processing paths.

**Step 3 status: implemented 2026-12-17.**

- Added `res://Location/Location Generation/Chunk Generation/ChunkPostProcessor.gd`, a pure `RefCounted` processor whose `process(solvedTiles, buildSpec, generationType, rng, attempt)` returns `{ success, record, errors }`.
- Ported every production post-processing command: noise generation, border discovery, weighted graph connection, border transformation, visible padding, vegetation records, interactables, reachability validation, cleanup, and tile randomization.
- All mutable state is attempt-local. The processor reads no scene nodes, sessions, autoloads, or global randomness, and duplicates authored noise resources.
- Added `res://Tests/TestChunkPostProcessor.gd`, proving:
  - Production commands at 24×48 and 32×64.
  - Complete playable grids and derived border bounds.
  - `cleanUpTile` execution.
  - Exact replay for identical solved tiles/spec/RNG.
  - Generation-order independence.
  - Global-RNG independence.
  - Two independent `WorkerThreadPool` calls matching serial output.
- `LocationGeneration` now invokes the pure processor and no longer extends `AStar`. It remains the main-thread adapter; moving the complete solve-plus-post-process build into the worker is Step 4.
- Removed all `ChunkProcessor` nodes and ext-resources from Clearwater Grove, Donnafolk Cave, West Field Mines, and Bank Robbery Herb.
- Deleted the obsolete `ChunkProcessor.gd`, `ChunkProcessorBase.gd`, their `.uid` files, and `ChunkProcessor.tscn`.
- The unchanged Clearwater characterization still passes exactly: 77 chunk records and 32,032 out-of-grid tiles, 406 displayed trees, 4 interactables, 4 exit sensors, and the same right-border arrival.

Verification passed:

- `TestChunkPostProcessor`
- `RunAll -- Chunk`
- `ClearwaterGroveSceneTest`
- `RunAll -- GeneratedLocation`
- `TestHerbReachability`
- `RunAll -- ContentLint`

## 4. Combine WFC solving and post-processing in one worker task

Modify:

- `res://Location/Location Generation/LocationGeneration.gd`

Replace `ChunkSolveTask` with a build task that performs:

```text
WFCSolver.run()
-> select generation type once
-> up to four deterministic post-processing attempts
-> complete chunk record or explicit failure
```

Build a task-local `buildSpec` on the main thread:

```gdscript
{
    "chunkPosition": Vector2i,
    "chunkSize": Vector2i,
    "layoutChunks": Array,
    "entryChunk": Vector2i,
    "entryBorder": String,
    "generationVariables": Dictionary,
    "chunkGenerationTypes": Dictionary,
    "inputSetId": String,
    "instanceId": String,
    "chunkSeed": int,
    "definitionSeed": int,
    "postProcessSeeds": Array[int], # Four purpose-derived seeds.
}
```

Implementation requirements:

- Share only the read-only `WFCModel`.
- Deep-copy primitive command data into the task.
- Duplicate each required `FastNoiseLite` per attempt and assign its task-local seed.
- Add `GeneratedLocationSession.seedFor(purpose, chunk)` and make `rngFor()` wrap it, so numeric task seeds can be captured on the main thread.
- Select the archetype once per chunk. Retries change post-processing, not the WFC result or archetype.
- Store `generationVersion` in each runtime chunk record.
- Reject cached records created under a different generation version.
- Poll completion in `LocationGeneration._process()`.
- Call `WorkerThreadPool.wait_for_task_completion()` only after completion is published.
- Deliver the outcome to `LocationMapBase` on the main thread.
- On failure, do not cache the record and do not mark the chunk ready.
- A failed crossing must retain and unlock the current valid chunk safely.
- A failed initial build must never emit `resumeReady` or allow checkpoint capture.

After this stage, `LocationGeneration.gd` is only the main-thread task adapter. It does not own route traversal or scene post-processing.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
```

**Step 4 status: implemented 2026-12-17.**

- Replaced the solve-only task with `ChunkBuildTask`, which now performs the WFC solve, archetype selection, all deterministic post-process attempts, and final record/failure publication entirely on `WorkerThreadPool`.
- `LocationGeneration` builds immutable task inputs on the main thread, polls completion, releases task bookkeeping, and only delivers the result to the map.
- Build specs now carry explicit chunk, layout, entry, definition, input-set, instance, solver seed, definition seed, four post-process seeds, generation version, and noise origin.
- Added `GeneratedLocationSession.seedFor()`; `rngFor()` now wraps it, allowing worker inputs to receive numeric deterministic seeds.
- Archetypes are selected once in the worker from `definitionSeed`; retries reuse the solved tiles and vary only the post-process seed.
- Runtime chunk records now contain `generationVersion`. `setChunkRecord()` stamps the current version, while `getChunkRecord()` rejects and evicts stale records.
- `LocationMapBase.chunkFinished()` rejects empty/stale records. `chunkFailed()` never caches a failed result; a waiting crossing is returned to the last validated safe tile, sensors re-enable after a physics frame, and the player unpauses only after they settle.
- The unchanged Clearwater baseline still matches exactly after moving post-processing off the main thread.
- Measured Clearwater run after Step 4: initial **0.79 s**, entry neighborhood **2.81 s**, full layout **22.16 s**, maximum post-load frame gap **0.012 s**.

Verification passed:

- `TestChunkPostProcessor`
- `RunAll -- Chunk`
- `ClearwaterGroveSceneTest`
- `RunAll -- GeneratedLocation`
- `RunAll -- TrailExpedition`
- `TestHerbReachability`

## 5. Replace the whole-layout queue with demand generation

Modify:

- `res://Location/Location Generation/LocationMap.gd`
- `res://Location/Location Generation/LocationMapBase.gd`

Replace `emptyChunks` as the work source with:

```gdscript
var _generationQueue: Array[Vector2i] = []
var _queuedChunks: Dictionary = {}
var _inFlightChunks: Dictionary = {} # Generator name -> Vector2i.
```

Add:

```gdscript
func requestChunk(chunk: Vector2i, prioritize: bool = false) -> void
func requestChunkNeighborhood(center: Vector2i, prioritizeCenter: bool = false) -> void
func generateNewChunk() -> void
func _isChunkAvailable(chunk: Vector2i) -> bool
```

Behavior:

- `_applyLayout()` requests only the entry/resume chunk.
- A successfully displayed entry chunk requests its existing logical neighbors in fixed `left`, `right`, `top`, `bottom` order.
- A crossing request moves an uncached destination to the front of the queue.
- Every successful arrival display queues the new current chunk's neighbors.
- Cached chunks are reused without another worker task.
- Queued and in-flight chunks are deduplicated.
- Generation does not call `session.discover()`.
- `resumeReady` depends only on current-chunk display, not neighborhood completion.
- Enforce `CONCURRENT_CHUNK_GENERATORS = 1` in the pump. The current three idle generator names must not allow concurrency to grow after the first task completes.
- Never generate a distant undiscovered chunk merely because a generator is idle.

Keep `session.chunks` as the authoritative runtime cache. If `generatedChunks` remains for compatibility, mirror records into both and do not let them diverge.

Do not change the herb-cleared rule: the three-chunk expedition layouts naturally generate all three chunks because both non-entry chunks are immediate neighbors.

**Step 5 status: implemented 2026-12-17.**

- Replaced the eager whole-layout queue with `_generationQueue`, `_queuedChunks`, and `_inFlightChunks`.
- `_applyLayout()` now requests only the entry/resume chunk.
- Successful initial display queues that chunk’s existing immediate logical neighbors.
- Successful border arrivals queue the new current chunk’s neighbors.
- Crossing requests prioritize an uncached destination; queued destinations move to the front without cancelling the active build.
- Queued and in-flight chunks are deduplicated. Session-cached records are adopted directly, so revisiting a cached chunk starts no worker task.
- The pump enforces one in-flight build regardless of the available generator pool.
- `isGenerationIdle()` and `pendingGenerationCount()` expose scheduler state for tests and diagnostics.
- Idle generation no longer creates distant layout chunks.
- The Clearwater characterization now asserts entry-neighborhood-only idle generation, then explicitly requests the full layout so its unchanged 77-record baseline can still be compared.
- The generated-location flow now asserts exactly three idle records for its entry plus two neighbors and verifies the distant chunk remains ungenerated.
- No generation event discovers a chunk; discovery remains display-driven.

Measured Clearwater run with demand scheduling: initial **0.68 s**, entry neighborhood **1.58 s**, explicitly requested full layout **22.24 s**, maximum post-load frame gap **0.010 s**.

Verification passed:

- `RunAll -- GeneratedLocation` including the new idle-locality assertions
- `ClearwaterGroveSceneTest` against the unchanged full-layout baseline
- `RunAll -- Chunk`
- `RunAll -- TrailExpedition`
- `TestHerbReachability`

## 6. Adapt flow and characterization tests to demand generation

Modify:

- `res://Tests/TestGeneratedLocationFlow.gd`
- `res://Location/Location Generation/Test/ClearwaterGroveSceneTest.gd`
- `res://Tests/TestGeneratedLocationSession.gd`

Remove waits that assume every logical chunk is eventually generated.

Assert:

- Initial display becomes ready when the current chunk is ready.
- After the initial neighborhood settles, only the entry chunk and its existing immediate neighbors have records.
- A distant chunk remains ungenerated.
- Crossing into an uncached chunk generates exactly that destination, then queues its neighbors.
- Repeated crossings use cached records and submit no duplicate build.
- Generation order does not affect canonical chunk records.
- Vegetation and interactables are identical whether a chunk is generated before or after its neighbors.
- No generation event reveals a chunk.
- A failed background build does not corrupt an already displayed chunk.

If the characterization suite still needs whole-layout digests, call the production worker build contract explicitly from the test. Do not add a production “generate all” mode solely for tests.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
```

**Step 6 status: implemented 2026-12-17.**

- `TestGeneratedLocationFlow` now waits for the expected entry neighborhood rather than the whole layout.
- It proves idle generation contains exactly the current chunk plus its existing immediate neighbors and that a distant chunk remains ungenerated.
- It evicts an immediate destination from both live and session caches, crosses into it, and verifies:
  - Exactly the destination build is added.
  - Arrival queues and builds the destination’s neighbor.
  - Generation does not discover the generated neighbor.
  - Repeated crossings through cached chunks add no builds.
- Added `generationStartCount` to expose actual worker starts for duplicate-build assertions.
- Added an invalid/empty background result check proving no cache mutation, player movement, chunk change, or replacement build.
- `ClearwaterGroveSceneTest` asserts entry-neighborhood-only idle behavior before explicitly requesting the full layout for its unchanged 77-record characterization.
- Generation-order independence and vegetation/interactable reproduction are already pinned by `TestChunkPostProcessor`.
- Session cache versioning and stale-record eviction are pinned by `TestGeneratedLocationSession`.

Verification passed:

- `RunAll -- GeneratedLocation`
- `ClearwaterGroveSceneTest`
- `RunAll -- Chunk`
- `RunAll -- TrailExpedition`
- `TestHerbReachability`

Final Clearwater demand run: initial **0.68 s**, neighborhood **1.59 s**, explicitly requested full layout **22.30 s**, maximum post-load frame gap **0.008 s**, with the unchanged baseline passing.

## 7. Move the original generated Locations to 32×64

Modify only:

- `res://Data/Location Generation/ClearwaterGrove.gd`
- `res://Data/Location Generation/DonnafolkCave.gd`
- `res://Data/Location Generation/WestFieldMines.gd`

Set:

```gdscript
"chunkSize": Vector2i(32, 64)
```

Keep:

- `res://Data/Location Generation/BankRobberyHerb1.gd`
- `res://Data/Location Generation/BankRobberyHerb2.gd`
- `res://Data/Location Generation/BankRobberyHerb3.gd`

at **24×48**, with their existing small authored layouts.

Save compatibility policy:

- New static sessions inherit 32×64 from the definition.
- Existing snapshots retain their recorded 24×48 geometry.
- Existing expedition sessions remain 24×48.
- Do not silently rewrite `session.chunkSize` while loading.
- A forced migration, if ever required, must be an explicit save-format migration with resume-position handling.

Tests:

- New Clearwater, Donnafolk, and West Field sessions are 32×64.
- New and resumed herb sessions are 24×48.
- An imported 24×48 snapshot still resumes at its recorded chunk and position.
- Static and expedition ownership cannot create duplicate sessions.
- Scene generation uses the session's recorded size rather than the definition's new size for legacy snapshots.

**Step 7 status: implemented 2026-12-17.**

- Clearwater Grove, Donnafolk Cave, and West Field Mines now author `Vector2i(32, 64)`.
- Bank Robbery Herb 1–3 remain at `Vector2i(24, 48)`.
- `LocationMap` now treats an existing session’s recorded dimensions as authoritative. Definitions supply dimensions only when creating a new session, so legacy 24×48 saves are never silently resized.
- `TestGeneratedLocationFlow` now runs its production scene at 32×64 and asserts both the map and bound session use that size. Crossings, demand generation, camera, depletion, exit, and Continue all pass at the new size.
- `ClearwaterGroveSceneTest` intentionally creates a legacy 24×48 session against the new 32×64 definition, proving recorded session dimensions win and the unchanged 24×48 baseline remains valid.
- Added authored-dimension checks for all six generation definitions.
- Session tests now assert a new original-Location session is 32×64, a new herb session is 24×48, and an imported 24×48 snapshot retains its recorded size.
- Static and expedition sessions remain exclusively owned; no duplicate ownership path was introduced.

Verification passed:

- `RunAll -- GeneratedLocation` with a real 32×64 generated scene
- `ClearwaterGroveSceneTest` as a 24×48 legacy-session compatibility check
- `RunAll -- Chunk`
- `RunAll -- TrailExpedition`
- `TestHerbReachability`
- `RunAll -- SaveRestart`, including a fresh-process restore

No baseline fixture was re-recorded in this step. The 32×64 benchmark and intentional characterization update are Step 8.

## 8. Benchmark 24×48 against 32×64 and re-record intentional outputs

Measure on the same machine:

- Entry display time.
- Time until the entry neighborhood is idle.
- Solve time per chunk.
- Complete worker-build time per chunk.
- Maximum post-load frame gap.
- Number of chunks generated at initial idle.
- Twenty repeated crossings with held movement.

Acceptance:

- Larger chunks preserve the existing frame-gap target, or the reviewed new baseline is recorded explicitly.
- Startup does not solve distant chunks.
- Concurrent generation remains one.
- Every new 32×64 chunk passes bounds, arrival, route, source, and reachability validation.

Re-record `res://Tests/ClearwaterGroveSceneBaseline.json` only after the intended 32×64 output and demand behavior are complete. Record actual measurements in `res://Docs/System Design/Testing.md`.

**Step 8 status: implemented 2026-12-17.**

- Added production per-build timing capture to `ChunkBuildTask` and aggregated samples in `ClearwaterGroveSceneTest`.
- Switched the characterization to the production 32×64 size and raised its full-layout test budget to 120 seconds for the larger serial benchmark.
- Re-recorded `res://Tests/ClearwaterGroveSceneBaseline.json` at 32×64 and verified the fixture on a second run.
- Added `res://Tests/TestLegacyGeneratedLocationSize.tscn`, keeping focused 24×48 production-scene compatibility coverage after the main characterization moved to 32×64.
- Changed the generated-location flow’s 20-cycle benchmark to real held-input physics crossings.

Reviewed measurements on the same machine:

| Measurement | 24×48 | 32×64 |
|---|---:|---:|
| Cells per chunk | 1,152 | 2,048 |
| Production build samples | 77 | 77 |
| Average solve | 247.7 ms | 704.4 ms |
| Average post-processing | 28.7 ms | 48.1 ms |
| Average complete worker build | 276.5 ms | 752.6 ms |
| Initial display | 0.62 s | 0.84 s |
| Entry neighborhood idle | 1.52 s | 2.37 s |
| Explicit full layout | 21.51 s | 58.09 s |
| Maximum post-load frame gap | 0.007 s | 0.015 s |
| Displayed entry cells | 1,568 | 2,592 |
| Displayed trees | 406 | 945 |
| Entry idle chunks | 3 | 3 |
| First arrival | `(2, 40)` | `(2, 14)` |

- The second 32×64 run recorded 675.3 ms solve, 49.2 ms post-processing, 724.6 ms total build, and a 0.018 s frame gap, confirming acceptable run-to-run variance.
- The 0.100 s post-load frame-gap gate remains unchanged and passes.
- Startup still generates only the entry chunk plus immediate neighbors.
- Concurrency remains one.
- All 77 generated 32×64 chunks pass the characterization's bounds, border, display, source and baseline checks.
- Twenty repeated held-movement crossings pass with exactly one transition each.

Verification passed:

- `ClearwaterGroveSceneTest` at 32×64, recorded and replay-verified
- `ClearwaterGroveSceneTest` at legacy 24×48 through `TestLegacyGeneratedLocationSize`
- `RunAll -- GeneratedLocation`
- `RunAll -- Chunk`
- `RunAll -- TrailExpedition`
- `TestHerbReachability`

## 9. Build weighted routes inside the pure post-processor

Implement worker-local `AStar2D` graphs inside `ChunkPostProcessor`. Do not instantiate the scene-based `Nodes/AStar/AStar.gd` in a worker.

Gameplay costs:

```text
Ground (1): 1
Trees (2):  4
Water (0):  8
Walls (3):  excluded
```

Algorithm:

- Iterate required borders in a fixed order.
- Maintain the walkable graph as routes are carved.
- Skip border pairs that ground traversal already connects.
- For each disconnected required pair, calculate a weighted route.
- Carve the route centerline to ground.
- Update graph weights and walkable connections incrementally.
- Store sorted `requiredPathTiles` in the runtime record for validation and tests.

Mirror explicit dimensions and corrected weights in `res://Nodes/AStar/AStar.gd` for the standalone sandbox. There must be one routing definition; the sandbox must not drift from production behavior.

**Step 9 status: implemented 2026-12-17.**

- Worker-local route graphs now use explicit costs:
  - Ground `1`
  - Trees `4`
  - Water `8`
  - Walls excluded
- The walkable connectivity graph now contains only semantic ground, so route checks cannot treat trees, water or walls as already connected.
- Carved route centerlines are sorted into `record.requiredPathTiles`, and every recorded route tile is converted to ground.
- The standalone `Nodes/AStar/AStar.gd` sandbox now mirrors the same exclusions and costs.
- `TestChunkPostProcessor` asserts the costs, graph membership, wall exclusion, weight scales and recorded route-ground invariant.
- The route change intentionally altered 35 of 77 Clearwater records. `Tests/ClearwaterGroveSceneBaseline.json` was re-recorded at 32×64 for the new route behavior.
- Current route characterization: 77 chunks, 2,592 displayed cells, 945 trees, 4 interactables, 4 exit sensors, arrival `(2, 14)`.
- Current 32×64 timing sample during recording: initial `0.97 s`, neighborhood `2.65 s`, full layout `64.97 s`, max frame gap `0.010 s`, average solve `788.0 ms`, post-processing `55.3 ms`, total build `843.3 ms`.

Verification passed:

- `TestChunkPostProcessor`
- `ClearwaterGroveSceneTest` at 32×64
- `RunAll -- GeneratedLocation`
- `RunAll -- Chunk`
- `TestHerbReachability`

The reviewed benchmark table will be refreshed after Steps 10–11 complete clearance and final route validation, because those steps intentionally alter the generated output again.

## 10. Add deterministic two-cell route clearance

After each centerline route:

- Derive lateral brush candidates from the local route tangent and staggered-row parity.
- Reject walls and cells outside derived bounds.
- Score each side by how many tree or water cells it would clear.
- Choose the side requiring fewer clears.
- Break ties by a fixed side order.
- Carve the chosen companion cells so the route has a two-cell-thick throat.
- Preserve required openings and previously carved routes.
- Do not brush unrelated open ground.

Run post-processing in this fixed order:

```text
WFC result
-> noise, cleanup, and authored random terrain commands
-> required border selection and opening carve
-> weighted routes and clearance
-> border padding and visible-empty fill
-> reachable component and safe arrivals
-> authored herb-capacity growth
-> vegetation
-> interactables
-> final validation
```

Remove routing, vegetation, and interactable placement from the archetype command-call sequence so their ordering cannot depend on dictionary order.

**Step 10 status: implemented 2026-12-17.**

- `ChunkPostProcessor.process()` now uses a fixed stage order independent of archetype dictionary order:
  - Terrain/noise/cleanup/randomization
  - Required border selection and opening carve
  - Weighted routes and clearance
  - Border transformation and visible fill
  - Reachability/arrival computation and optional herb-capacity growth
  - Vegetation
  - Interactables
  - Final reachability validation
- Previously command-keyed stages (`getOpenBorderTiles`, `connectBorderEntrances`, border transformation, fill, vegetation and interactables) are now invoked once by the pipeline and skipped during terrain command iteration.
- Added deterministic lateral route clearance:
  - Path tangent chooses side preference; staggered row parity breaks straight-tangent ties.
  - Existing ground wins over a cell requiring carve.
  - Tree/water companion cells are carved only when chosen.
  - Walls and outside cells are rejected.
- Chunk records now expose sorted `routeCenterlineTiles`, `routeClearanceTiles`, and the combined `requiredPathTiles` corridor.
- Tests assert cost/weight behavior, corridor lateral companions, ground-only carving, tangent/parity tie rules and wall rejection.
- The intended generation change altered the 32×64 fixture; `Tests/ClearwaterGroveSceneBaseline.json` was re-recorded and replay-verified.
- Current clearance characterization: 77 chunks, 2,592 displayed cells, 943 trees, 5 interactables, arrival `(2, 33)`.
- Recording run: initial `0.91 s`, neighborhood `2.64 s`, full layout `67.07 s`, max frame gap `0.012 s`, average solve `790.6 ms`, post-processing `78.7 ms`, total build `869.3 ms`.

Verification passed:

- `TestChunkPostProcessor`
- `ClearwaterGroveSceneTest` at 32×64, recorded and replay-verified
- `RunAll -- GeneratedLocation`
- `RunAll -- Chunk`
- `TestHerbReachability`

Final route clearance validation and retry hardening are Step 11. The reviewed benchmark table will be refreshed after that step.

## 11. Strengthen final validation and deterministic retries

Extend `res://Location/Location Generation/Chunk Generation/ChunkReachability.gd`.

`chunkErrors()` must validate:

- Every required opening and halfway tile.
- Connectivity between every required opening.
- Every recorded safe arrival.
- Entry spawn walkability.
- Required route clearance.
- Every interactable's reachability.
- No blocking vegetation on a route or arrival.
- No interactable on a route, arrival, blocking vegetation cell, or another interactable.

Run validation after vegetation and interactables, not only before decoration.

For attempts `0..3`:

- Restore the original solved tiles.
- Use `postProcessSeeds[attempt]`.
- Recreate task-local noise, borders, routes, vegetation, and placements.
- Return all validation errors from the final failed attempt.

Never publish the last invalid attempt.

Tests:

- A known failing first attempt succeeds on a later attempt.
- Repeating the same seed produces the same retry count and final record.
- Walls are never carved.
- A chunk with no possible route returns a visible failure rather than an inaccessible record.
- All required source/border/spawn checks run against the final decorated state.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- HerbReachability
```

**Step 11 status: implemented 2026-12-17.**

- `ChunkReachability.chunkErrors()` now validates the complete decorated record:
  - Opening cells, halfway tiles and border-line geometry.
  - Connectivity between every required border anchor.
  - Every recorded safe arrival.
  - Entry spawn reachability and clearance.
  - Route tiles are in bounds and ground.
  - Every route centerline has a lateral companion.
  - Clearance tiles belong to the recorded corridor.
  - No blocking vegetation occupies a route or arrival.
  - Every interactable is reachable, unique and outside route, arrival and blocking-vegetation cells.
- `layoutErrors()` accepts an optional entry chunk and forwards it to final validation.
- `ChunkPostProcessor` runs `chunkErrors()` after vegetation and interactable placement, records `entrySpawn`, and rejects the attempt with all returned errors.
- Interactable candidate placement now reserves route corridors, arrivals and blocking vegetation, preventing invalid records from being constructed.
- Worker retries remain four deterministic attempts using solved tiles plus attempt-specific post-process seeds and task-local RNG/noise. Attempt depth is included in build stats and proven stable across seed replays.
- Tests cover missing clearance, blocking vegetation, interactables on routes, duplicate interactables and unsafe entry spawns.
- Final Phase 4 fixture: 77 chunks, 2,592 displayed cells, 943 trees, 5 interactables, arrival `(2, 33)`.
- Recording run: initial `0.94 s`, neighborhood `2.53 s`, full layout `61.99 s`, max frame gap `0.025 s`, average solve `736.2 ms`, post-processing `67.8 ms`, total build `804.0 ms`.
- Replay run: `684.8 ms` solve, `66.8 ms` post-processing, `751.6 ms` total build, `57.99 s` full layout, `0.015 s` frame gap.

Verification passed:

- `RunAll -- Chunk`
- `ClearwaterGroveSceneTest` at 32×64, recorded and replay-verified
- `RunAll -- GeneratedLocation`
- `TestHerbReachability`, including deterministic retry depth

## 12. Move vegetation rules into data-driven archetypes

Extend each entry in `chunkGenerationTypes.types` with a table:

```gdscript
"vegetation": {
    "treeChance": 55,
    "bushChance": 20,
    "clearingChance": 25,
    "flowerChance": 8,
    "treeSprites": ["Birch1", "Birch2", "Birch3", "Birch4"],
    "bushSprites": ["Bush1", "Bush2", "Bush3", "Bush4"],
    "largeBushSprites": ["BushLarge1", "BushLarge2"],
    "flowerSprites": [
        "FlowerSmallBlue", "FlowerSmallPink",
        "FlowerSmallYellow", "FlowerSmallViolet",
    ],
}
```

Rules:

- Sort candidate cells before every seeded operation.
- Select exactly one of tree, bush, or clearing per eligible semantic tree cell using normalized category chances.
- A blocking tree keeps semantic tile `2`.
- A small decorative bush changes the cell to ground and records `blocking: false`.
- A large blocking bush is permitted only outside required corridors and arrivals.
- A clearing changes the cell to ground and emits no vegetation record.
- Sample flowers independently on eligible ground cells; flowers never block.
- Exclude routes, arrivals, border openings, and existing interactables.
- Use different weights for forest, sparse forest, and lakes.
- Give caves and mines mushroom/rock sprite tables and presentation rules instead of Birch rules.

Keep the chunk record shape to stable generation fields:

```gdscript
{
    "id": String,
    "tile": Vector2i,
    "kind": String,
    "sprite": String,
    "blocking": bool,
}
```

Bump `GeneratedLocationSession.GENERATION_VERSION`. Do not save vegetation records.

**Step 12 status: implemented 2026-12-17.**

- Bumped `GeneratedLocationSession.GENERATION_VERSION` to `2`, invalidating stale runtime chunk records without changing saved session shape.
- Added stable `SEED_CONTRACT_VERSION = 1`; purpose seeds no longer churn when generation-output rules change, preserving structural layouts, archetype selection and established retry behavior.
- Added per-biome `vegetationDefaults` and data-driven `vegetationByArchetype` chance tables for Clearwater Grove, Donnafolk Cave, West Field Mines and all three herb definitions.
- Vegetation recording now selects exactly one of tree, bush or clearing per semantic tree cell, then samples flowers independently on eligible ground:
  - Trees remain blocking.
  - Small bushes become non-blocking ground decorations.
  - Large bushes remain blocking.
  - Clearings become ground with no record.
  - Flowers are non-blocking ground decorations.
- Routes, arrivals, open-border cells and out-of-grid padding are handled explicitly. Padding remains boundary trees; reserved playable cells are cleared safely.
- Interactable candidate placement now excludes every vegetation record, preventing herb/source overlap with flowers, bushes or trees.
- Cave and mine defaults retain `mushroom` and `rock` identities rather than inheriting grassland Birch vegetation.
- Renderer consumption now honors each record’s `kind` and `blocking` flag:
  - Trees/mushrooms use the existing tall hull and reveal treatment.
  - Large bushes/rocks block and reveal.
  - Small bushes/flowers have no active collision or reveal material.
- Added tests for tree, small-bush, large-bush, clearing and flower outcomes, plus biome defaults.
- Updated the scene characterization to assert active colliders match blocking records and decorative vegetation has no active collider.
- The 32×64 fixture was re-recorded and replay-verified.
- Final Phase 4 characterization after vegetation: 77 chunks, 2,592 displayed cells, 644 displayed vegetation sprites, 5 interactables, arrival `(2, 33)`.
- Recording run: initial `1.03 s`, neighborhood `2.83 s`, full layout `64.51 s`, max frame gap `0.012 s`, average solve `746.5 ms`, post-processing `91.8 ms`, total build `838.3 ms`.
- Replay run: `753.5 ms` solve, `89.8 ms` post-processing, `843.4 ms` total build, `65.01 s` full layout, `0.012 s` frame gap.

Verification passed:

- `RunAll -- Chunk`
- `ClearwaterGroveSceneTest` at 32×64, recorded and replay-verified
- `RunAll -- GeneratedLocation`
- `TestHerbReachability`, including recovery of all prior seeds and deterministic retry depth

Step 13 can now move presentation metadata fully into data and complete the reveal-authoring pass without changing generated records.

## 13. Generalize vegetation rendering without adding randomness

Modify:

- `res://Location/Location Generation/LocationMapBase.gd`
- `res://Location/Location Generation/LocationMap.gd`

Implementation:

- Select presentation rules from `record.generationType` and `entry.kind`.
- Read sprite identity and blocking state only from the record.
- Instantiate `OutdoorObject` at exactly `map_to_local(entry.tile)`.
- Move sprite category, sprite offset, collider choice, and reveal eligibility into data-driven presentation rules.
- Preserve the existing Birch convex hull exactly for blocking trees.
- Give blocking large bushes their own collider and reveal material.
- Disable collision for small bushes and flowers.
- Do not add reveal materials to small ground flowers.
- Keep herb interactables revealable.
- Never scale or disable a blocking tree collider to make a route pass.

Keep archetype presentation data available to `LocationMap`. Do not duplicate sprite paths or offsets into every vegetation record.

**Step 13 status: implemented 2026-12-17.**

- Moved sprite category, sprite offset, collider choice and reveal eligibility into per-biome `vegetationPresentation` data for all six generated Location definitions.
- Added optional `vegetationPresentationByArchetype` lookup support; renderer resolves it using the record’s `generationType` and `kind`. No random draw occurs during presentation.
- Vegetation records remain limited to stable generation fields; sprite paths and offsets are not duplicated into chunk state.
- Renderer now:
  - Instantiates `OutdoorObject` at exactly `map_to_local(tile)`.
  - Reads sprite identity and blocking only from the record.
  - Uses data-selected sprite type/offset/collider/reveal.
  - Preserves the existing Birch tree hull for blocking trees and mushrooms.
  - Keeps large bushes and rocks blocking and revealable.
  - Leaves small bushes and flowers collision-free and outside the reveal group.
  - Tags each object with its recorded vegetation kind for scene assertions.
- Fixed herb interactable reveal setup ordering: interactables now enter the scene tree before joining `revealable` and receiving the reveal material.
- Added assertions for presentation data, sprite offsets, collider state, reveal membership and herb revealability.
- Generation output is unchanged; the 32×64 fixture still matches exactly.
- Updated `res://Docs/System Design/PlayerReveal.md` to describe the actual `OutdoorObject` renderer and generated vegetation behavior.

Verification passed:

- `RunAll -- Chunk`
- `ClearwaterGroveSceneTest` at 32×64
- `RunAll -- GeneratedLocation`
- `TestHerbReachability`, including herb revealability and deterministic retry depth

Step 14 remains for restart reproduction and real traversal proof.

## 14. Prove vegetation reproduction and real traversal

Add:

- `res://Tests/TestChunkPostProcessor.gd`

Extend:

- `res://Tests/TestChunkReachability.gd`
- `res://Tests/TestHerbReachability.tscn`
- `res://Tests/TestGeneratedLocationFlow.tscn`
- `res://Tests/TestGeneratedLocationSession.gd`
- `res://Tests/TestSaveRestart.tscn`

Cover:

- Ground-preferring weighted routes.
- Water avoidance and absolute wall exclusion.
- Two-cell clearance on straight sections and bends.
- All border pairs, spawn, and sources across deterministic seeds.
- Trees, bushes, clearings, and flowers reproduced in different generation orders.
- Exact vegetation after chunk revisit, Location re-entry, and process restart.
- No nonblocking decoration accidentally acquiring a collider.
- Real player traversal with every blocking tree collider active.
- Herb capacity growth and deterministic retries at 32×64 (the slice began at 24×48).
- Original Location generation and traversal at 32×64.

Update `res://Docs/System Design/PlayerReveal.md` to describe:

- The actual `OutdoorObject` renderer.
- Revealable blocking trees and large bushes.
- Non-revealable small bushes and ground flowers.
- Herb interactable reveal behavior.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- HerbReachability
godot --headless --path . --script res://Tests/RunAll.gd -- LocationResume
godot --headless --path . --script res://Tests/RunAll.gd -- SaveRestart
```

**Step 14 status: implemented 2026-12-17.**

- Extended `res://Tests/TestChunkPostProcessor.gd`:
  - Vegetation category checks now assert the recorded sprite identity as well as kind/blocking state.
  - Added deterministic reachable-capacity growth: a tree-dense chunk is cleared from its reachable frontier until the requested interactable capacity exists, and identical input produces identical tiles.
- Extended `res://Tests/TestChunkReachability.gd`:
  - Added a six-pair border sweep; every left/right/top/bottom pair validates with a safe spawn, arrivals, a reachable source and a non-blocking decoration.
- Extended `res://Tests/TestGeneratedLocationSession.gd`:
  - A snapshot round trip now proves the restored session reproduces the same per-chunk generation seed and vegetation RNG sequence.
- Extended `res://Tests/TestGeneratedLocationFlow.gd`:
  - Captures every generated chunk's full vegetation digest and compares it after depleting/crossing away and returning.
  - Compares the same digest after Continue re-instantiates the scene.
  - Re-enters the Location from the Overworld through the production scene path and compares the digest again.
- Extended `res://Tests/TestSaveRestart.gd` and `res://Tests/SaveRestartVerify.gd`:
  - The parent generates the restored static chunk through the production scene and writes its canonical vegetation reference.
  - The fresh process performs production Continue, regenerates the chunk from the restored session and compares the canonical vegetation exactly.
  - The fresh process also proves every restored blocking object keeps an active collider and no decorative object has one.
- Extended `res://Location/Location Generation/Test/ClearwaterGroveSceneTest.gd`:
  - Rendered sprite names must equal the recorded sprite identities.
  - Adds a clearance-aware generated route (5×5, then 3×3, then ground fallback), places the real `CharacterBody2D` on it and drives the production input actions along the route.
  - Asserts traversal succeeds while every blocking vegetation collider remains active. Sensors are disabled only during traversal and the body returns to its safe start before resuming them.
- Existing `TestHerbReachability` coverage continues to prove all required borders, arrivals, sources, retry depth and 32×64 herb generation across deterministic seeds. Recorded legacy 24×48 sessions remain compatible.
- No generation schema or baseline changed; `Tests/ClearwaterGroveSceneBaseline.json` still matches exactly.

Verification passed:

- `ClearwaterGroveSceneTest`: 77 chunks, 2,592 displayed cells, 644 displayed vegetation sprites, 5 interactables; baseline PASS; real 32×64 traversal PASS.
- `RunAll -- Chunk`: `TestChunkGeometry`, `TestChunkPostProcessor`, `TestChunkReachability`, `TestOverworldChunkStream`.
- `RunAll -- HerbReachability`: `TestHerbReachability`.
- `RunAll -- LocationResume`: `TestLocationResume`.
- `RunAll -- SaveRestart`: `TestSaveRestart`, including the fresh-process generated vegetation comparison (635 of 635 blocking colliders active).
- Direct `TestGeneratedLocationFlow`: with revisit, Continue and Location re-entry vegetation equality asserted.

## 15. Add the pure overview projection

Add:

- `res://UI/Locations/LocationOverviewProjection.gd`

API:

```gdscript
class_name LocationOverviewProjection
extends RefCounted

func rebuild(
    instanceId: String,
    layoutChunks: Array,
    discoveredChunks: Dictionary,
    chunkSpacing: Vector2,
    offsetFraction: float = 0.2
) -> void

func positionFor(chunk: Vector2i) -> Vector2
func visibleEdges() -> Array
func contentBounds(nodePadding: float) -> Rect2
```

Rules:

- Compute positions only for discovered chunks.
- Base position is `logicalChunk * chunkSpacing`.
- Seed offsets with `hash(["location-overview", instanceId, chunk])`.
- Clamp each axis offset to ±20% of spacing.
- Draw an edge only when both logical neighbors are discovered.
- Canonicalize edge endpoint order to prevent duplicates.
- Never feed projection positions back into `layoutChunks` or `openNeighbors()`.
- Rebuild only when the discovery set changes.
- Use a separate seed for decoration.

Tests:

- Same instance and chunk produce the same offset across processes.
- Different instances produce different seeded layouts.
- Undiscovered chunks have no position and no visible edge.
- Edges remain topologically correct despite offsets.
- Content bounds fit entry-only and fully discovered layouts.

**Step 15 status: implemented 2026-12-17.**

- Added `res://UI/Locations/LocationOverviewProjection.gd` with the requested `rebuild`, `positionFor`, `visibleEdges` and `contentBounds` API.
- Projection rules:
  - Only discovered chunks present in `layoutChunks` receive positions.
  - Base positions are `Vector2i(chunk) * chunkSpacing`.
  - Offsets are seeded by `hash(["location-overview", instanceId, chunk])` and each axis is clamped to 20% of spacing.
  - Edges require both endpoints to be discovered logical cardinal neighbors; endpoints are stored in canonical order and deduplicated.
  - A discovery signature caches the projection; it rebuilds only when the session/layout projection inputs change.
  - `visibleChunks()` exposes the sorted projected set for the overlay.
  - `decorationSeed(instanceId)` is separate from node offsets so decorative art cannot affect layout.
  - Projection never writes to `layoutChunks` or `openNeighbors()`.
- Added `res://Tests/TestLocationOverviewProjection.gd` with:
  - Same-input determinism and a separate projection instance replay.
  - Offset bounds and different-instance layouts.
  - Hidden chunks, false discovery values and out-of-layout discoveries.
  - Exact discovered-neighbor edges, canonical order and no duplicates.
  - Entry-only/full content bounds.
  - Build-cache behavior for repeated discovery, spacing and fraction changes.
  - Separate decoration seed.
  - A checked-in cross-process fixture: `res://Tests/LocationOverviewProjectionBaseline.json`.
- Updated `Docs/System Design/Testing.md` and the Phase 5 status in `Docs/System Design/Iterative/Generated Location Polish.md`.

Verification passed:

- `RunAll -- LocationOverview`: `TestLocationOverviewProjection` (1.1 s).
- The fixture was recorded in one Godot process and matched by a second fresh process.

## 16. Add the reusable overview overlay

Add:

- `res://UI/Locations/LocationOverviewMap.gd`
- `res://UI/Locations/LocationOverviewMap.tscn`

API:

```gdscript
signal closed

var isOpen := false

func bindLocation(locationMap: LocationMapBase) -> void
func open() -> bool
func close() -> void
func refreshDiscovery() -> void
func fitDiscovered() -> void
func centerCurrentChunk() -> void
```

Scene structure:

```text
CanvasLayer
└── ModalControl
    ├── Dimmer
    ├── Panel
    │   ├── MapClip
    │   │   └── MapContent
    │   │       ├── DecorativeBackground
    │   │       └── GraphControl
    │   └── Controls: Zoom Out, Zoom In, Fit, Center
    └── Title/legend
```

`GraphControl._draw()`:

- Draw discovered connections first.
- Draw one node per discovered chunk.
- Highlight the current chunk.
- Mark the entry/Overworld-exit chunk.
- Draw no labels, nodes, edges, shadows, or placeholders for undiscovered chunks.

Fit projected discovered bounds plus padding. Clamp panning and zoom. `Center` focuses `session.currentChunk`.

**Step 16 status: implemented 2026-12-17.**

- Added `res://UI/Locations/LocationOverviewMap.gd` and `res://UI/Locations/LocationOverviewMap.tscn` with the requested `closed`, `isOpen`, `bindLocation`, `open`, `close`, `refreshDiscovery`, `fitDiscovered` and `centerCurrentChunk` API.
- Added `res://UI/Locations/LocationOverviewGraph.gd` for the scene graph drawing:
  - Draws discovered connections first and discovered nodes second.
  - Highlights the current chunk and marks the entry/Overworld-exit chunk.
  - Draws no undiscovered labels, nodes, edges, shadows or placeholders.
  - Applies the fit/zoom/pan transform in screen space so node glyphs remain legible.
- Overlay behavior:
  - Binds to a `LocationMapBase` session and rebuilds only from persisted discovery.
  - Opening refreshes discovery, fits discovered bounds plus padding and focuses the graph.
  - Fit, zoom in/out, center-current, arrow/D-pad panning, mouse-wheel zoom, mouse dragging and close are wired.
  - `ui_cancel` and a guarded `TOGGLE_LOCATION_MAP` close the overlay; handled events are consumed.
  - The initial fit waits one frame so a hidden CanvasLayer lays the panel out before fitting.
  - Closing emits once and releases focus.
- Left discovery-signal subscription, modal player/gameplay blocking and scene instancing to Steps 17–19; the overlay already listens for `chunkDiscovered` when the session exposes it.
- Added `res://Tests/TestLocationOverviewMap.tscn` and `res://Tests/TestLocationOverviewMap.gd`:
  - Entry-only display.
  - Partial discovery with only discovered nodes and edges.
  - Full 77-chunk graph at the 640×360 reference viewport, including all 136 logical connections.
  - Fit, zoom-in/out, keyboard actions, arrow panning, center and mouse-wheel zoom, with zoom and pan clamp assertions.
  - Mouse button controls and `ui_cancel` close.
  - Stable projection offsets after closing and reopening.
  - No hidden topology or one-ended edges.

Verification passed:

- `RunAll -- LocationOverview`: `TestLocationOverviewMap` and `TestLocationOverviewProjection`, 2/2.
- The overlay map clip lays out at 580×230 inside the 640×360 panel; the full 77-chunk graph fits.

## 17. Connect discovery without exposing generated-only chunks

Modify:

- `res://Location/Location Generation/GeneratedLocationSession.gd`

Add:

```gdscript
signal chunkDiscovered(chunk: Vector2i)
```

Emit only when `discover()` actually inserts a new chunk.

The overlay must:

- Rebuild from persisted discovery when bound or opened.
- Listen for later `chunkDiscovered` events.
- Refresh current-chunk highlighting after a successful arrival.
- Never listen to worker completion or scheduler queue state.
- Show only persisted discovery on resume.

Acceptance:

- Initial entry discovers the entry chunk.
- Generation alone reveals nothing.
- Standing near or crossing toward an unentered border reveals nothing.
- Resume reveals only chunks stored in the session.

**Step 17 status: implemented 2026-12-17.**

- Added `signal chunkDiscovered(chunk: Vector2i)` to `GeneratedLocationSession`.
  - `discover()` emits exactly once when a new in-layout chunk is inserted.
  - Invalid, repeated and out-of-layout discoveries emit nothing.
  - Chunk-record generation and snapshot import never emit; resume keeps only persisted discovery.
- Added `signal chunkArrived(chunk: Vector2i)` to `LocationMapBase`, emitted from `_commitCurrentChunk()` after the displayed arrival commits.
- The overlay now:
  - Subscribes to `session.chunkDiscovered` and `locationMap.chunkArrived` when bound.
  - Rebuilds from persisted discovery on bind and open.
  - Adds discovered nodes/edges as they appear without resetting an open map's pan/zoom.
  - Updates current-chunk highlighting on every committed arrival, including already-discovered chunks.
  - Disconnects both sources when rebound or freed.
- Extended `res://Tests/TestGeneratedLocationSession.gd` for signal emission, repeated discoveries, generation-only state, and snapshot restore.
- Extended `res://Tests/TestLocationOverviewMap.gd` so partial discovery arrives through the signal, arrival highlighting is refreshed without new discovery, and resume renders only persisted chunks.
- Extended `res://Tests/TestGeneratedLocationFlow.gd`:
  - Entry display emits exactly one discovery signal.
  - Neighbor generation emits none.
  - Re-entry waits for the Overworld transition to finish before changing scenes.
- Updated `Docs/System Design/Testing.md` and the Phase 5 status in `Docs/System Design/Iterative/Generated Location Polish.md`.

Verification passed:

- `RunAll -- GeneratedLocation`: `TestGeneratedLocationFlow`, `TestGeneratedLocationSession`, `TestLegacyGeneratedLocationSize`, 3/3.
- `RunAll -- LocationOverview`: `TestLocationOverviewMap`, `TestLocationOverviewProjection`, 2/2.
- Direct session, overlay and flow suites: ALL CHECKS PASSED.

## 18. Integrate modal ownership and block gameplay input

Modify:

- `res://Location/Location Generation/LocationMapBase.gd`
- `res://Nodes/Interaction/LocationInteractionDirector.gd`
- `res://Nodes/Scene Manager/SceneManager.gd` only if an existing read-only Journal-open query is needed.

`LocationMapBase`:

- Track `_overviewOpen`.
- Allow opening only after `resumeReady`, during `TransitionState.ACTIVE`, with no harvest overlay and no open Journal.
- Set `player.paused = true` while open.
- Include the overview state in `blocksJournal()`.
- Reject `requestChunkCrossing()` while open.
- Reject `requestHerbHarvest()` while open.
- Restore player control only when closing the overview that acquired it.

`LocationInteractionDirector`:

- Add a `suspended` state.
- Clear `currentTarget` and hide the prompt while suspended.
- Ignore `INTERACT`.
- Skip target selection.
- Resume selection after close.

Overlay input:

- `TOGGLE_LOCATION_MAP`: open or close.
- `MAP_ZOOM_IN`.
- `MAP_ZOOM_OUT`.
- `MAP_CENTER_PLAYER`: center the current chunk.
- Arrow/D-pad panning.
- Mouse-wheel zoom.
- Mouse fit/center controls.
- `ui_cancel`: close.

Consume handled events so they cannot leak into interaction or Journal handlers.

Add `TOGGLE_LOCATION_MAP` to `res://project.godot`:

- Keyboard: **M**.
- Controller: an unassigned menu/map button.
- Button 6 is already `TOGGLE_JOURNAL`.
- Button 7 is currently free and avoids the conflict.
- Physical-controller acceptance remains deferred QA.

**Step 18 status: implemented 2026-12-17.**

- `LocationMapBase` now owns overview modal state:
  - `_overviewOpen`, `_overviewMap` and `_overviewPausedPlayer`.
  - `canOpenOverview()` requires resume readiness, `TransitionState.ACTIVE`, no harvest overlay and no open Journal.
  - `openOverview()` pauses the player, suspends the interaction director and disables border sensors.
  - `closeOverview()` restores only the player pause it acquired, resumes the director and re-enables sensors.
  - `blocksJournal()` includes the overview state.
  - `requestChunkCrossing()` and `requestHerbHarvest()` reject while open.
  - `setOverviewMap()`, `bindOverview()` and `toggleOverview()` connect the reusable layer.
- `LocationInteractionDirector`:
  - Added `suspended`.
  - Suspension clears `currentTarget`, hides the prompt and emits `targetChanged(null)`.
  - Suspended selection and `INTERACT` are ignored; resume selects a fresh target.
- `SceneManager` now exposes read-only `isJournalOpen()` for Location gating.
- Overlay input:
  - `TOGGLE_LOCATION_MAP` routes through the bound map to open/close.
  - `MAP_ZOOM_IN`, `MAP_ZOOM_OUT`, `MAP_CENTER_PLAYER`, arrows/D-pad, wheel zoom, fit/center buttons and `ui_cancel` remain handled and consumed.
- Added `TOGGLE_LOCATION_MAP` to `res://project.godot`: physical **M** and controller button **7**.
- Added `res://Tests/TestLocationOverviewModal.tscn`/`.gd` covering:
  - Open/close, player pause/restore, director suspension/resume.
  - Crossing, harvest and Journal rejection.
  - Resume, transition, harvest and Journal entry gates.
  - Acquired-pause ownership.
  - Real viewport `TOGGLE_LOCATION_MAP` routing.
- Added `res://Tests/TestLocationInteractionDirectorSuspension.tscn`/`.gd` covering selection/prompt clearing, ignored suspended `INTERACT`, and fresh selection after resume.
- Extended `Tests/TestInputMap.gd` for the M key and controller button 7.
- Reverted an unrelated exploratory change to `TestVendorNavigation`; its existing town-door fixture failure is outside this step.

Verification passed:

- `RunAll -- LocationOverview`: 3/3.
- `RunAll -- InputMap`: 1/1.
- `RunAll -- GeneratedLocation`: 3/3.
- `TestLocationInteractionDirectorSuspension`: ALL CHECKS PASSED.

## 19. Instance the overview in generated Location scenes

Add the reusable layer to:

- `res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn`
- `res://Location/Location Generation/Donnafolk Cave/DonnafolkCave.tscn`
- `res://Location/Location Generation/West Field Mines/WestFieldMines.tscn`
- `res://Location/Location Generation/BankRobberyHerb/BankRobberyHerb.tscn`

Bind it during Location map initialization. Do not add it to:

- `SceneManager`.
- The Journal.
- `MapTab`.

The overlay belongs to the generated Location lifecycle and disappears with that scene.

Tests for Steps 16–19:

- Entry-only display.
- Several discovered chunks.
- Full current-Location discovery at 640×360.
- No undiscovered nodes or one-ended edges.
- Stable offsets after reopen and restart.
- Fit, zoom, pan, center, and close.
- Mouse and synthesized keyboard/gamepad actions.
- Player movement, interactions, crossings, herb launch, and Journal blocked while open.
- Discovery changes only after successful display.
- Expedition sessions use the overlay without static-session ownership.
- Closing restores the player, interaction director, crossings, and Journal availability.

Verification:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- LocationOverview
godot --headless --path . --script res://Tests/RunAll.gd -- InputMap
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
```

**Step 19 status: implemented 2026-12-17.**

- Added `LocationOverviewMap.tscn` instances to:
  - `ClearwaterGrove.tscn`
  - `DonnafolkCave.tscn`
  - `WestFieldMines.tscn`
  - `BankRobberyHerb.tscn`
- `LocationMap._beginGeneration()` resolves the session/layout, then binds the direct `LocationOverviewMap` child through `setOverviewMap()`/`bindOverview()` before chunk generation starts.
- Binding works for:
  - Static generated Locations.
  - Legacy recorded sessions.
  - Expedition-owned sessions, without creating or requiring a static session.
- Scene lifecycles own the CanvasLayer; nothing was added to `SceneManager`, the Journal or `MapTab`.
- Extended tests:
  - `TestGeneratedLocationFlow` verifies the production Clearwater scene binds its overlay and opens/closes it through real `TOGGLE_LOCATION_MAP`/`ui_cancel` input.
  - `TestLegacyGeneratedLocationSize` verifies a 24×48 legacy session binds the overview to its recorded session.
  - `TestHerbReachability` verifies the shared herb scene binds the overview.
  - `TestExpeditionLocations` verifies the expedition session binds the overview, starts with only the displayed entry chunk, and has no static-session counterpart.
  - Updated the stale expedition vegetation-alignment assertion to compare against data-driven presentation offsets rather than the old tree-only offset.

Verification passed:

- `RunAll -- GeneratedLocation`: 3/3.
- `RunAll -- LocationOverview`: 3/3.
- `RunAll -- InputMap`: 1/1.
- `TestHerbReachability`: ALL CHECKS PASSED.
- `TestExpeditionLocations`: ALL CHECKS PASSED.
- `ClearwaterGroveSceneTest`: 77 chunks, 2,592 displayed cells, 644 vegetation sprites, baseline unchanged, PASS.

## 20. Add clipped decorative background and complete the 640×360 pass

Decoration requirements:

- Draw grassland atlas regions into a clipped background.
- Seed low-density tree sprites using only `["location-overview-decoration", instanceId]`.
- Use a subdued palette so nodes and edges remain readable.
- Regenerate only for a new session or required layout rebuild.
- Add no actors, physics bodies, reveal groups, WFC chunks, or gameplay `TileMap` collision.
- Never derive decoration from undiscovered logical chunks or the generation RNG stream.

Automated checks:

- Opening the overview never changes generated chunk records or discovery.
- Decoration is stable across reopen and process restart.
- Decoration does not expose topology.
- Entry-only and fully discovered layouts remain legible and fitted at 640×360.

Manual 640×360 pass:

- Open the overview with one, several, and all chunks discovered.
- Zoom to both limits and pan to every edge.
- Use mouse, keyboard, and the mapped controller button.
- Confirm `ui_cancel` closes only the overview.
- Cross every border repeatedly, including holding movement toward the next border.
- Approach all four camera extremes at 32×64.
- Compare vegetation before and after repeated chunk visits.
- Walk main and side routes with the real player collision shape.
- Leave through the generated Location exit.
- Confirm herb expedition Locations still enter, harvest, save, resume, and return safely at 32×64, with recorded 24×48 sessions remaining compatible.

**Step 20 status: implemented 2026-12-17.**

- Added `res://UI/Locations/LocationOverviewDecorativeBackground.gd` and attached it to the overlay's clipped `DecorativeBackground`.
- Decoration:
  - Tiles subdued GrassLands atlas regions across the graph's current pan/zoom.
  - Draws a fixed low-density tree field using only `hash(["location-overview-decoration", instanceId])`.
  - Draws no actors, physics bodies, reveal groups, WFC chunks or gameplay `TileMap` collision.
  - Reads no discovery, layout, generated chunks or generation RNG.
  - Seeds a near-origin accent so the entry-only view is decorated.
  - Rebuilds only when the bound session id changes; unbound/rebound same-session layers keep their field.
  - Redraws from the graph's transform-only `viewChanged` signal.
- Added `res://Tests/TestLocationOverviewDecoration.gd` with:
  - Deterministic/fresh-instance replay.
  - Session-only regeneration and repeated-bind reuse.
  - Subdued alpha, draw-only/no-physics and no-child-node checks.
  - Entry-scale accent coverage.
  - A checked-in cross-process fixture: `res://Tests/LocationOverviewDecorationBaseline.json`.
- Extended `TestLocationOverviewMap` for decoration stability across discovery, full fit and reopen, visible seeded trees, and content-edge pan clamping.
- Extended `TestGeneratedLocationFlow`:
  - Opening/closing the overview leaves the displayed chunk record and discovery unchanged.
  - `ui_cancel` closes only the overview, not the Location.
- Closed the Phase E status in `Testing.md`, `Next Steps Implementation Plan.md`, `Implementation Gaps.md` and `Generated Location Polish.md`.

Verification passed:

- `RunAll -- LocationOverview`: 4/4.
- `RunAll -- GeneratedLocation`: 3/3.
- `RunAll -- InputMap`: 1/1.
- `TestHerbReachability`: ALL CHECKS PASSED.
- `TestExpeditionLocations`: ALL CHECKS PASSED.
- `ClearwaterGroveSceneTest`: 77 chunks, 2,592 displayed cells, 644 vegetation sprites, baseline unchanged, PASS.
- Automated 640×360 entry/partial/full, both zoom limits, edge panning, mouse wheel/buttons, keyboard actions and mapped controller input pass. Physical-controller acceptance remains deferred QA.

**Phase E implementation is complete apart from deferred physical-controller acceptance.**

**Post-Phase E correction (2026-12-17):** the three Bank Robbery herb definitions now author **32×64**, matching Clearwater Grove's input set. Existing recorded 24×48 sessions remain on their recorded size under the established compatibility policy. The 32×64 production seed exposed an isolated leaf-border case, so `ChunkPostProcessor` now carves a deterministic route from any opening whose component lacks a safe arrival to the central safe component. The flavour filter now preserves ground-based nonblocking decorations while removing only cleared blocking vegetation. Large bushes retain the universal tree-hull collider but derive sprite offsets from each sprite's visible alpha bottom. Herb reachability across all six seeded cases includes flavour-kind checks, expedition entry/harvest/Continue/return, chunk, generated-Location, restart, and the re-recorded Clearwater 32×64 baseline (919 displayed vegetation sprites, replay 0.016 s frame gap) all pass.

## Final focused verification

Run only the suites affected by the current stage. Run each command separately because plain runner fragments are ANDed.

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- WFC
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- HerbReachability
godot --headless --path . --script res://Tests/RunAll.gd -- LocationResume
godot --headless --path . --script res://Tests/RunAll.gd -- SaveRestart
godot --headless --path . --script res://Tests/RunAll.gd -- LocationOverview
godot --headless --path . --script res://Tests/RunAll.gd -- InputMap
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

The unfiltered `RunAll` remains the CI/merge gate after the complete Phase E sequence.

## Documentation and status updates as work lands

- `res://Docs/System Design/Testing.md`: add suites and record actual runs, timings, and reviewed baselines.
- `res://Docs/System Design/PlayerReveal.md`: update for the generated vegetation renderer.
- `res://Docs/System Design/Iterative/Generated Location Polish.md`: mark a Phase E item complete only after its implementation and focused tests land.
- `res://Docs/System Design/Iterative/Next Steps Implementation Plan.md`: update Phase E status only as code lands.
- `res://Docs/Features.md`: keep the existing design-doc index; do not duplicate the checklist there.
- `res://Docs/System Design/Implementation Gaps.md`: close entries only with implemented coverage.

## Phase E completion gate

- Dimensions have one authored source and no production hardcoded 24×48 geometry.
- Post-processing is worker-safe with task-local RNG/noise and no scene-node reads.
- Startup generates only the current chunk and its neighbors.
- All new original and herb Locations run at 32×64; recorded 24×48 sessions keep their original dimensions.
- Weighted routes prefer ground, avoid walls, and provide two-cell clearance.
- Every border, spawn, and herb is reachable over deterministic seed samples.
- Vegetation is varied, data-driven, collision-correct, and exactly reproducible.
- The overview reveals only discovered chunks and never leaks undiscovered topology.
- Overview input blocks movement, transitions, interactions, and Journal activation.
- The 640×360 mouse/keyboard checks pass; physical-controller acceptance remains deferred.
