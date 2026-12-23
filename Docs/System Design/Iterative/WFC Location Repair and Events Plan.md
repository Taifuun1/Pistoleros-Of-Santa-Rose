# WFC Location Repair and Events Plan

**Status: WFC 0–6 implemented (2026-12-23); automated and non-controller 640×360 acceptance passed, the unfiltered `RunAll` gate passed 121/121 tests, and the Issues/Features close-out is complete. Physical-controller acceptance remains deferred QA.** This plan addresses the `WFC Locations` issues in [Issues](../../Issues.md) and the `WFC Location Events` backlog in [Features](../../Features.md). It builds on [Generated Location Polish](Generated%20Location%20Polish.md) and [Events Implementation Plan](Events%20Implementation%20Plan.md), rather than replacing their completed generation, event, and combat-return foundations.

## 1. Review and scope

The open issue text is older than much of the current WFC runtime. Repair and verify the current code instead of reimplementing landed systems.

| Requested area | Current implementation | Remaining work |
|---|---|---|
| Camera edges | WFC 0 measured equal four-corner and full-logical bounds, but Clearwater's camera is `(0,0,780,390)` while rendered terrain occupies `(-48,-24,876,438)` because out-of-grid padding tiles are rendered | Clip terrain presentation to playable cells and keep the playable camera boundary; verify rendered bounds equal the Camera2D rectangle on every side |
| Chunk-crossing fade | `requestChunkCrossing()` already locks movement and sensors | Replace the immediate visual swap with a 0.5 s fade-out and 0.5 s fade-in; generation may wait only behind the opaque frame |
| Arrival placement | Recorded, deterministic safe arrivals and a bounded fallback exist | Prove exact, repeatable placement; do not reintroduce border spawning or random fallback placement |
| Entrance indicators | `Assets/Indicators/LocationChunkEntrance.png` and its Aseprite source exist but are unused | Render the animation on every authored playable opening tile, distinct from outward sensor tiles |
| Clearwater Grove generation | `LocationMap` deliberately generates the active chunk and immediate logical neighbors on demand | Prove multi-hop production traversal. More idle generation is not the goal; unreachable later chunks would be the defect |
| Nothing/event on arrival | Deterministic three-action arrival planning, format-3 chunk state, held event choices, and exact Shootout return are implemented | Retain these contracts through the fade sequence |
| Immediate Shootout on arrival | Implemented in WFC 5: distinct direct-Shootout action with `location_chunk` source, canonical Zone encounter selection and no Event popup | WFC 6 non-controller/automated acceptance completed 2026-12-23; physical-controller acceptance remains deferred QA |
| Explored-chunk overview map | `UI/Locations/LocationOverviewMap.*` already projects only persisted discovery and supports fit, zoom, pan, center, close and modal blocking | Repair observed visual defects at 640×360: stretched/gapped grass background, zoom-dependent decoration clutter, fixed-size nodes overlapping into an unreadable block at full fit, hidden edges, and highlight markers drawn beneath later neighbors |

Only the grouped WFC issues are in scope. Unrelated issues, a WFC solver rewrite, new Zones/encounters, and broad vegetation work are excluded.

## 2. Target behavior and invariants

1. Camera limits describe playable ground, not tall vegetation or generation padding. Test every edge independently and do not multiply Camera2D zoom into world-space limits.
2. A crossing follows `ACTIVE -> FADING_OUT -> WAITING_FOR_GENERATION (if needed) -> COMMITTING -> FADING_IN -> ACTIVE`. Cached crossings show approximately one second of transition; slow generation extends only the opaque wait.
3. Movement, border signals, interactions, Journal/overview, and arrival actions stay blocked until the destination and sensors settle. No Event opens beneath the fade.
4. Arrival is deterministic for one session, destination, and direction, at `map_to_local()` of the selected safe tile and outside active border sensors.
5. Every playable tile in an authored chunk-to-chunk `openBorder.tiles` set gets one animated indicator. Outward sensors get no indicator; the explicit Overworld exit keeps its presentation.
6. Entering an uncached chunk prioritizes it and then queues its neighbors; revisiting a cached chunk starts no duplicate build.
7. A newly discovered non-entry chunk resolves to exactly one persisted action: `none`, `event`, or `shootout`. Resolved and deliberately empty chunks never reroll.
8. Direct `shootout` starts a canonical encounter after arrival/fade settling without an `Events` popup. An `event` may launch combat only after its terminal result is acknowledged.
9. An accepted direct or Event-driven launch resolves its chunk once and captures the exact generated origin. Failure stays pending without an auto-retry loop or modifier-duration consumption.
10. Existing 24×48 sessions, 32×64 generation, expedition ownership, discovery/depletion, checkpoint readiness, and New Game reset remain valid.
11. Generated semantic tile ids still mean water 0, ground 1, trees 2, and walls 3. Terrain rendering alone changes; WFC records and gameplay walkability are not rewritten to hide an atlas/terrain-authoring defect.

## 3. Implementation sequence

Each phase lands code, focused tests, and relevant documentation together. Do not mark later phases complete from this contract alone.

### Code-level shared contracts

#### Geometry and rendering queries

Keep `ChunkGeometry` free of autoload writes and worker-side scene access. The new bounds query is main-thread-only and reads a `TileMap`; it does not belong in worker post-processing:

```gdscript
# Returns global ground bounds; invalid TileMap/chunk size returns an empty Rect2.
static func playableWorldBounds(tileMap: TileMap, chunkSize: Vector2i) -> Rect2
```

For every boundary cell returned by `borderCells()` for all four borders, transform `map_to_local(cell)` plus the isometric diamond offsets `(±tile_size.x / 2, 0)` and `(0, ±tile_size.y / 2)` through `tileMap.to_global()`. Accumulate min/max over all resulting points. WFC 0 showed this produces the same playable rectangle as the current four-corner calculation at the shipped tileset; the helper is still the single shared boundary calculation, while the actual edge fix belongs in terrain clipping. `_applyCameraLimits(record)` uses `floori(bounds.position.x/y)`, `ceili(bounds.end.x)`, `ceili(bounds.end.y + _bottomTreeSpriteOverhang(record))` and calls `camera.reset_smoothing()`; the bottom overhang measures active in-grid bottom-border sprite art beyond the playable diamond so trunk bases are not clipped. Remove the test's duplicated footprint arithmetic.

Add test-only inspection helpers on the map only where existing test patterns already expose runtime state:

```gdscript
func getEntranceIndicatorTiles() -> Array[Vector2i]
```

Do not add RNG, scene-node discovery, or persistent rendering state to `GeneratedLocationSession`.

#### ChunkTransition scene and map sequencing

Author this stable tree at CanvasLayer layer 8, below SceneManager's transition layer 10:

```text
ChunkTransition (CanvasLayer, process_mode = ALWAYS)
└── FadeRect (ColorRect, full rect, initially transparent)
```

`UI/Locations/ChunkTransition.gd` owns only presentation:

```gdscript
signal fade_out_finished
signal fade_in_finished

const FADE_SECONDS := 0.5
var fading := false

func fade_out() -> void
func fade_in() -> void
func reset_immediate() -> void
func is_opaque() -> bool
```

Each run kills any prior tween, keeps `FadeRect.mouse_filter = MOUSE_FILTER_STOP` while active, and restores `MOUSE_FILTER_IGNORE` at rest. Map logic, not the scene, owns player/session state. Replace the current transition enum with `{ ACTIVE, FADING_OUT, WAITING_FOR_GENERATION, COMMITTING, FADING_IN }` and keep these map-owned fields:

```gdscript
var _crossingOriginChunk: Vector2i
var _crossingPausedPlayer := false
var _crossingSuspendedDirector := false
```

`requestChunkCrossing(direction)` retains all current destination/opening/player guards, plus `_state == ACTIVE` and `!_overviewOpen`/`!isLocationEventOpen()`. On success it snapshots `currentChunk`, sets `_requestedChunk`/`_requestedDirection`, acquires each control once, sets `FADING_OUT`, calls `requestChunk(_requestedChunk, true)` for an uncached destination, and awaits the shared fade-out. Cached and uncached requests never commit before the opaque signal.

After the fade-out, retain `WAITING_FOR_GENERATION` until `generatedChunks.has(_requestedChunk)`. The existing `_process()` branch calls `_commitArrival()` only at that point. `_commitArrival()` sets `COMMITTING`, performs `_displayCurrentChunk()`, `showArrivalChunk()`, physics/sensor settling, and discovery exactly as today, then starts fade-in. Only its final phase performs, in order:

```text
requested fields cleared -> ACTIVE -> restore director/player ->
requestChunkNeighborhood(currentChunk) -> _offerLocationEvent(_lastCommitWasFirstDiscovery)
```

`_offerLocationEvent()`, `_on_scene_changed_for_location_event()`, `canOpenOverview()`, `requestHerbHarvest()`, and `requestChunkCrossing()` must all fail while `_state != ACTIVE`. `blocksJournal()` also returns true for every non-ACTIVE crossing, so visible chunk fades cannot leak Journal input. `chunkFailed()` clears only the current request, revalidates/restores the origin's safe position and controls, fades in, and never writes discovery for the failed destination.

#### Test synchronization

Tests await `ChunkTransition.fade_out_finished`/`fade_in_finished` or the map's settled `ACTIVE` state, rather than frame sleeps. They record the order `[fade_out_finished, chunkArrived, fade_in_finished, event opened]` and assert `player.paused` and blocked modal/crossing APIs throughout. Existing `_physicalCrossing()` helpers continue to use real input and `move_and_slide`; add separate direct-request failure tests instead of weakening those helpers.

### WFC 0 — Characterize current behavior and establish failing seams

**Status: implemented (2026-12-23).** `Tests/TestWFCCharacterization.tscn` is the phase's regression seam; no production behavior or generation output changed. Focused checks passed for `TestWFCCharacterization`, `TestGeneratedLocationFlow`, `TestChunkGeometry`, `TestLocationEventPlanner`, `TestLocationEventFlow`, `TestGeneratedLocationSession` and `ClearwaterGroveSceneTest`. The measured baseline lives in [Testing](../Testing.md#wfc-0-characterization-baseline).

1. ✅ Ran the existing generated-Location, geometry, planner, event-flow, session and production Clearwater Grove checks before adding the characterization.
2. ✅ Recorded both supported logical footprints, missing scene hooks, the eventless-action gap and Clearwater Grove's `0/0` event rules.
3. ✅ Drove three real Clearwater Grove logical crossings with on-demand generation: `(0,0) → (1,0) → (2,0) → (2,1)`. It reached depth 3 with 7 generated and 4 discovered chunks, so later chunks are reachable; the original symptom is not a scheduler dead end. Captured six 640×360 real-window references under [WFC0 Visual Baseline](../../WFC0%20Visual%20Baseline/README.md).
4. ✅ Built the semantic tileset diagnostic. Ground, water and trees currently paint source 1 with terrain set/terrain `0/0`, `0/1` and `0/2`; semantic wall cells are empty because terrain set 0 declares only three terrains while the authored four-terrain set is set 1.
5. ✅ Reused existing test seams; no parallel solver harness or generation change was introduced.

**WFC 0 findings that revise later phases:** the four-corner envelope and the complete logical tile footprint are identical at both 24×48 (588×294) and 32×64 (780×390); the camera defect is instead that generated padding tiles are rendered outside the playable footprint. Clearwater's camera occupies `(0,0,780,390)` while its rendered terrain occupies `(-48,-24,876,438)`, extending 48 px on each horizontal side and 24 px above/below. WFC 1 therefore clips terrain presentation to the playable chunk rather than expanding camera limits over generation padding.

**Exit gate:** met — current evidence distinguishes existing safety/event behavior from missing fade/indicator nodes, the direct-Shootout gap, the padding-versus-camera mismatch and the unpainted wall terrain. Generation baselines are unchanged.

### WFC 1 — Align rendered terrain with the camera/playable footprint

**Status: implemented (2026-12-23), including the tree-border follow-up from the rendered review.** `ChunkGeometry.playableWorldBounds()` is the shared camera-bound calculation. `LocationMapBase._renderTerrain()` renders playable semantic terrain plus the bounded WFC padding: non-corridor padding is enforced as trees, while carved outward entrance corridors retain ground terrain.

1. ✅ Preserved padding records and separated render filtering through `_renderableTerrainRecordTiles()`: in-grid cells keep their tile type, bounded out-of-grid cells render from their enforced tree/corridor semantics.
2. ✅ Restored the previous boundary-tree behavior in `ChunkPostProcessor`: selected openings are transformed before `cleanUpBorders()`, non-opening boundary bands become tree tiles before routing, and weighted graphs/clearance cannot carve through that ring.
3. ✅ `recordVegetation()` forces non-opening boundary trees to the biome tree kind and blocking state even when ordinary vegetation rules would create clearings or bushes. All padding cells are forced to tree semantic ids before outward opening corridors are carved back to ground.
4. ✅ Replaced the camera's private four-corner arithmetic with `ChunkGeometry.playableWorldBounds()` over the full boundary footprint and global transform.
5. ✅ Added fixed 24×48 and 32×64 bounds, transform, invalid-input, in-grid rendering, forest/corridor padding coverage and camera assertions.
6. ✅ Bumped `GENERATION_VERSION` to 3 and intentionally re-recorded the Clearwater scene fixture.

**Result:** the playable footprint remains `(0, 0, 780, 390)`. The bottom camera limit is `398`: the active bottom-border Birch sprites are 100 px tall with offset `-36`, which extends their trunks 8 world pixels below the playable diamond bottom at 390. Only in-grid vegetation records instantiate sprites; padding tree terrain remains as the forest backdrop behind the complete tree ring. The outer border occupies `(-48, -24, 876, 438)`, enclosing the camera view; all 2,592 solved cells render as playable terrain, enforced forest padding, or continued ground entrance corridors, never exposed unintended ground/water padding. Generated gameplay semantics and carved crossing corridors remain intact. At 640×360 zoom 2, the real Camera2D centers clamp to `(160,90)`, `(620,90)`, `(160,308)` and `(620,308)`. The 24×48 legacy session also covers its camera with the border. The rendered review showed forest coverage at all closed sides with ground paths continuing through entrances instead of tree tiles at their ends, and complete bottom-border trunks with green coverage below them.

**Proof:** `TestChunkPostProcessor`, `TestChunkGeometry`, extended `TestWFCCharacterization`, `TestGeneratedLocationFlow`, `TestLegacyGeneratedLocationSize`, `TestHerbReachability`, and the re-recorded production Clearwater Grove scene test.

**Exit gate:** met — no closed playable edge shows a hard tileset seam; the tree border, open ground corridors and crossings are deterministic and reachable, and both supported chunk sizes pass geometry, rendering and reachability checks.

### WFC 2 — Prove deterministic arrivals and add animated opening indicators

**Status: implemented (2026-12-23).** `Location/Entities/Chunk Entrance/LocationChunkEntranceIndicator.tscn` is an authored 24×24, eight-frame, 10 fps looping `default` animation sliced from `LocationChunkEntrance.png`, centered on the tile origin with no physics nodes. All four generated Location scenes author a y-sorted `Entities/ChunkEntrances` container before `Actors`.

1. ✅ Authored the indicator scene and its presentation-only `LocationChunkEntranceIndicator.gd`; runtime map code only instances and configures it.
2. ✅ `LocationMapBase._renderChunkEntrances()` renders one indicator at `map_to_local(tile)` for each `openBorder.tiles` entry whose logical destination satisfies `session.hasChunk(currentChunk + direction)`. Indicators store `tile` and `border` metadata; `getEntranceIndicatorTiles()` reads the actual children sorted for tests.
3. ✅ The indicator is centered on the tile diamond in the `z_index = 1` `ChunkEntrances` layer above vegetation, with actors ordered afterward within the Entities tree. First-outside-grid sensor cells remain unmarked, and the entry top-border Overworld exit has no chunk-crossing indicator.
4. ✅ Flow tests assert exact counts, tiles, metadata, positions, looping animation frames/speed, collision absence, crossing/Continue/revisit reconstruction and the four-orientation 640×360 rendered review. The indicators render above tree canopies without hiding the player.
5. ✅ Repeated A→B and B→A crossings pin the same selected cells and exact `map_to_local()` positions, preserving two-tile-inward selection, bounded search, body clearance and sensor settling.

**Result:** Clearwater Grove entry displays 43 indicators across its logical openings and the first crossed destination displays 50; the legacy 24×48 entry passes the same indicator checks. Repeated flow crossings selected `A→B (2,24)` at `(60,150)` and `B→A (29,27)` at `(720,168)`. The four direction captures showed the ground animation on right, bottom, left and top openings above adjacent tree canopies. Persistent herb interactables stay outside the player reveal group/material so they remain visible when the player approaches them.

**Proof:** `TestGeneratedLocationFlow`, `TestLegacyGeneratedLocationSize`, `TestWFCCharacterization`, and the re-recorded `ClearwaterGroveSceneTest`.

**Exit gate:** met — every real opening is marked, sensors are unchanged, and repeated arrivals are safe and deterministic in cell and computed position.

### WFC 3 — Add the one-second chunk-crossing transition

**Status: implemented (2026-12-23).** `UI/Locations/ChunkTransition.tscn` and `ChunkTransition.gd` are an always-processing `CanvasLayer` on layer 8 below SceneManager's layer 10. Its full-rect black `FadeRect` starts transparent with `mouse_filter = IGNORE`, uses `MOUSE_FILTER_STOP` while fading, exposes `fade_out_finished`/`fade_in_finished`, `FADE_SECONDS = 0.5`, `fading`, `reset_immediate()` and `is_opaque()`, and kills any prior tween when a new fade starts. All four generated Location scenes instance it as `ChunkTransition`.

1. ✅ Replaced the three-state crossing enum with `ACTIVE -> FADING_OUT -> WAITING_FOR_GENERATION (if needed) -> COMMITTING -> FADING_IN -> ACTIVE`. `requestChunkCrossing()` snapshots the origin, direction and acquired player/director controls once, locks sensors/director/player, starts fade-out, requests an uncached destination, and commits only after `fade_out_finished`. Generation failure and missing nodes recover without a timeout deciding placement.
2. ✅ `_commitArrival()` displays and places the destination while opaque, enables and settles destination sensors, applies discovery once, then begins fade-in. Only after `fade_in_finished` does it clear requested fields, set `ACTIVE`, restore only acquired director/player controls, queue the destination neighborhood and offer the Location arrival Event.
3. ✅ `requestChunkCrossing()`, `requestHerbHarvest()`, `canOpenOverview()`, `blocksJournal()` and Event offering all reject every non-`ACTIVE` phase. Repeated/direct crossing requests during a fade cannot commit a second transition.
4. ✅ `chunkFailed()` in `FADING_OUT` or `WAITING_FOR_GENERATION` clears only the destination request, restores the validated origin-safe tile, keeps the destination undiscovered and unretried, fades back in, and restores only controls acquired by the failed crossing.
5. ✅ Extended tests assert phase/event ordering (`fade_out_finished -> chunk_arrived -> fade_in_finished -> event opened`), configured 0.5 s durations, measured cached/uncached transition time (~1.00 s), opaque lock states, held-movement lock across the load, cached/uncached/all-direction crossings, modal exclusion and forced generation-failure recovery.

**Result:** `TestGeneratedLocationFlow` observed cached and uncached crossings with order `[fade_out_finished, chunk_arrived, fade_in_finished]` at ~1.00 s, held movement stayed locked through fade-in, duplicate requests were rejected, and a forced destination build failure recovered the origin with clean controls and no discovery/retry. Pausing the player also suspends its animation tree so the Run cycle freezes on its current frame for the entire fade and resumes processing at `ACTIVE`. `TestLocationEventFlow` observed `[fade_out_finished, chunk_arrived, fade_in_finished, event_opened]`, with Journal/overview/harvest/crossing access blocked throughout. `TestExpeditionLocations`, `ClearwaterGroveSceneTest`, `TestLegacyGeneratedLocationSize` and `TestLocationOverviewModal` pass with the shared fade and unchanged generation baselines.

**Proof:** extended `TestGeneratedLocationFlow`, `TestLocationEventFlow`, `TestExpeditionLocations`, `TestWFCCharacterization`, `TestLocationOverviewModal`, `TestLegacyGeneratedLocationSize`, and `ClearwaterGroveSceneTest`.

**Exit gate:** met — cached transitions visibly take about one second, movement cannot leak during any phase, generation failures recover control, and arrival actions occur only after the destination is visible and interactive.


### WFC 3b — Repair the explored-chunk overview map's visual presentation

**Status: implemented (2026-12-23).** The captured defects below were fixed in `UI/Locations/LocationOverview*` without changing projection positions, discovery, modal behavior or WFC content.

**Observed before the repair (real 640×360 window; map clip 580×230):** Captured one-chunk entry-only, six-chunk partial discovery, and full discovery on both the 77-chunk test rectangle and the real seeded Clearwater layout (76 discovered nodes, 127 visible edges). Projection, discovery and modal behavior were correct; the visible defects were:

- **Ground decoration had no continuous coverage.** `LocationOverviewDecorativeBackground` stretched a 24×48 source region into a 96×84 world cell and scaled that cell with graph zoom. The region's nontransparent pixels occupy only atlas rows 22–47; at entry fit zoom 4 the 336 px-high destination left an approximately 154 px transparent band per row, producing broad dark stripes. The full fit (zoom ≈0.25) still showed horizontal banding instead of ground.
- **Decoration scale/density fought the graph.** Tree positions were seeded in world space, but sprites remained 18×38 screen pixels at every zoom. Entry-only showed one isolated accent tree in a mostly empty panel; the full layout showed dozens of same-sized trees competing with the markers, and panning or zooming changed the apparent density rather than the presentation staying subdued.
- **Full-fit markers overlapped into one block.** Node radius 7 plus 1.5 px outline gave a 17 px diameter at every zoom; the current ring was 26.5 px across and the entry diamond about 23.5 px across. At real full fit zoom 0.248, row spacing was only 13.9 px and column spacing 17.9 px before free-flow offsets, so the 76 nodes touched or overlapped and the 127 edges were hidden. The 77-chunk fixture at zoom 0.294 had the same failure.
- **Highlights could be overdrawn.** Entry/current decorations were emitted inside the sorted node loop, so later neighbor circles could paint over the diamond or current ring at dense fit scales. Existing tests asserted node/edge counts, projection positions and node centers inside the clip, but not background coverage, separation, edge visibility, highlight draw order or marker extents, so all of these passed before the repair.

1. ✅ Extended `Tests/TestLocationOverviewMap.tscn` at 640×360 across entry-only, partial discovery, the full 77-chunk reference layout and real Clearwater seed `20261210` full discovery. It asserts the decoration matches the Overworld tileset/tilemap configuration, covers the full clip, keeps nodes separated with visible edges, contains full marker extents inside the clip, keeps highlights clear of neighboring nodes, and renders the real layout's nodes/edges while retaining existing fit/zoom/pan/center/modal/resume/reopen checks.
2. ✅ Replaced the custom-drawn ground with an authored `GroundTiles` `TileMapLayer` using `OverworldTileset.tres` in the same configuration as the Overworld template (`tile_size 24×12`, `texture_region_size 24×48`, `y_sort_enabled = true`) and filled it with Grasslands ground and tree tiles. The session-seeded tile selection is deterministic and topology-free, tree tiles cover ~60% of cells, the grid covers the entire map clip, the layer has no modulate, and external tree object sprites were removed for now so only the Overworld tileset is drawn. The layer translates with graph panning and keeps a sliding filled cell window covering the visible clip.
3. ✅ Applied the shared `Assets/UI/UI.tres` theme to the overview modal control and removed the scene's custom panel style and font-size overrides. The title text uses ASCII punctuation supported by the theme font, and the panel, buttons and labels match the rest of the UI.
4. ✅ Added zoom-scaled node, outline, edge, current-ring and entry-marker metrics in `LocationOverviewGraph`. At real full Clearwater fit zoom, node outer radius is ~3.65 px and the current highlight outer radius ~5.48 px, keeping 76 nodes individually separated with visible 1 px connections and highlights clear of neighbors; higher zooms retain the full-size markers. Zoom-out now clamps at the fitted discovered content scale, so every allowed zoom state keeps the graph legible.
5. ✅ Moved entry/current highlights into a separate top pass after every edge and node fill, including entry-equals-current. `LocationOverviewMap.fitDiscovered()` now uses the graph's full visual-marker padding, and containment tests check marker extents rather than centers alone. Legend and marker semantics are unchanged.
6. ✅ Reviewed real 640×360 after-captures for entry-only, partial discovery, full 77-chunk discovery and full seeded Clearwater discovery: the unmodulated Overworld ground/tree tilemap fills the whole clip without seams, the modal uses the shared UI theme, all nodes and connections read as a graph, the current chunk and entry remain unambiguous, and markers stay unclipped.
7. ✅ Kept the repair scoped to `UI/Locations/LocationOverview*`, their tests and overview documentation (`Generated Location Polish` §11 and `Testing`). `LocationChunk`, `LocationTileset`, WFC terrain rendering, generation, layout/discovery semantics and gameplay baselines are unchanged.

**Proof:** extended `TestLocationOverviewMap` and `TestLocationOverviewDecoration`, unchanged passing `TestLocationOverviewProjection`, and recorded 640×360 entry/partial/full before-and-after visual review.

**Exit gate:** met — at 640×360 the map reads clearly with one, several and all discovered chunks; the unmodulated Overworld ground/tree tilemap fills the clip without gaps; nodes, edges and entry/current markers remain distinguishable and unclipped at fit and zoom states; existing modal, discovery and projection behavior is unchanged.

### WFC 4 — Prove Clearwater Grove exploration beyond the first neighborhood

**Status: implemented (2026-12-23).** `Tests/TestGeneratedLocationExploration.tscn` uses the production Clearwater Grove definition, input set, seed `20261210` and 32×64 chunk size. No scheduler or worker change was required.

1. ✅ Added `Tests/TestGeneratedLocationExploration.tscn` with a pure BFS over the generated session layout from the entry; it selected a three-edge route `(0,0) → (0,1) → (-1,1) → (-2,1)` with directions `bottom, left, left` without calling any whole-layout request helper.
2. ✅ Awaited entry idle locality first: only the entry chunk and its immediate logical neighbors generated (not the deeper route chunks). Then drove the real player body through each border sensor with held movement and the production fade. The first route chunk was cached from the entry neighborhood; each later route destination was uncached when crossed, built on demand behind the fade, and the prior arrival's newly queued neighborhood contained the next route chunk.
3. ✅ Discovery stayed false through fade/generation and changed only on display: each new chunk emitted exactly one `chunkDiscovered` while its map/session record and terrain were displayed in the `COMMITTING` phase. The forward route generated only 11 of 77 logical chunks, emitted one discovery per new chunk, and every route chunk was built exactly once with matching map/session records.
4. ✅ Revisited cached chunks along the route (back to `(0,1)` then forward to `(-2,1)`): exactly one arrival per crossing with no second crossings after fades, zero new builds/build statistics, no new discovery and no map/session record overwrites; generation stayed idle.
5. ✅ Saved and Continued at the farthest chunk `(-2,1)`: restored the same session id, seed, layout, persisted discovery and exact player position, regenerated the identical farthest chunk record, and settled resume generation locally at 4 of 77 chunks.

**Result:** Clearwater Grove exploration works three logical hops from the entry through ordinary real-player crossings with demand-only generation, and Continue at the farthest chunk restores the same session, chunk, player position and discovered set. `TestGeneratedLocationFlow` and `ClearwaterGroveSceneTest` retain their own locality/baseline coverage.

**Proof:** new `TestGeneratedLocationExploration`, plus passing `TestGeneratedLocationFlow` and `ClearwaterGroveSceneTest`.

**Exit gate:** met — Clearwater Grove is traversed several logical neighborhoods away and resumed from the farthest chunk without eagerly generating the full layout.

### WFC 5 — Complete the three distinct Location arrival actions

**Status: implemented (2026-12-23).** `GeneratedLocationSession` format 3 persists `{arrival_action, event_id, allows_shootout, resolved}` records with format-2/1 migration and strict action/id/flag validation. `LocationEventPlanner` validates optional `directShootoutChance` (default zero) and deterministically plans `none`, `event` or direct `shootout`. `LocationEncounterRequestBuilder` selects from the canonical Zone `EncounterPoolData` with a purpose-scoped session RNG and builds a validated `EncounterRequest` with source `location_chunk`; `LocationMapBase` dispatches direct Shootouts after fade/arrival settling without an Event popup, resolves only accepted launches, restores control on rejected requests, and retries pending plans through Continue. Production direct knobs are `ClearwaterGrove 50/25/0`, `DonnafolkCave 100/100/10`, `WestFieldMines 35/25/10`; the shared `ClearwaterGroveExpedition` inherits Clearwater Grove's knobs.

**Result:** first-discovery planning produces all three actions deterministically; direct Shootouts launch without Events and return through the existing exact static/expedition origin path; pending Continue and rejected-request recovery keep one pending plan; completed/resolved chunks never relaunch on return or revisit.

**Proof:** `Tests/TestGeneratedLocationSession.gd`, `TestLocationEventPlanner.gd`, `TestLocationEventFlow.tscn` (direct static rejected-launch retry, pending Continue, expedition descriptor return, no-repeat revisits), `TestEncounterFlow.tscn` (builder and `location_chunk` source), `TestSaveGame.tscn`, `TestWFCCharacterization.tscn` and `TestContentLint.gd` passed.

#### 5a — Persist and plan `none`, `event`, and `shootout`

1. Advance `GeneratedLocationSession` from format 2 to 3. A chunk record becomes:
   ```gdscript
   {
       "arrival_action": "none" | "event" | "shootout",
       "event_id": String,          # Nonempty only for event.
       "allows_shootout": bool,     # Event capability; true for direct shootout.
       "resolved": bool,
   }
   ```
2. Import format-2 records without changing their outcomes: a nonempty event id maps to `event`; an empty resolved id maps to `none`. Preserve pending/resolved flags and static/expedition ownership. Validate every action/id/flag combination atomically and reject unknown fields.
3. Extend `LocationEventPlanner.plan()` to return `arrival_action` alongside compatible fields. Retain `chance` as the any-action roll and `shootoutChance` as the chance that an Event permits encounter-bearing choices. Add `directShootoutChance` for the direct branch; default its absence to zero until authoring is reviewed.
4. Use separate purpose-scoped RNG for direct encounter selection. Sort candidates before weighted selection and never use global RNG. A Shootout-eligible plan with no legal canonical encounter remains a content error, not a no-event fallback.
5. Generalize the one-time resolution command to verify action, chunk, session, and expected event id. Keep a compatibility wrapper for existing Event callers if useful, but do not add a second chunk-state map.

Use these concrete domain changes:

```gdscript
const ARRIVAL_ACTIONS := ["none", "event", "shootout"]
const CHUNK_EVENT_STATE_KEYS := [
    "arrival_action", "event_id", "allows_shootout", "resolved",
]

func markChunkArrivalResolved(
    chunk: Vector2i, action: String, expectedEventId := ""
) -> bool
```

`markChunkEventResolved(chunk, eventId)` delegates to `markChunkArrivalResolved(chunk, "event", eventId)`. `none` requires an empty id, `allows_shootout == false`, and `resolved == true`; `event` requires a nonempty id; `shootout` requires an empty id and `allows_shootout == true`. Resolution is a single pending→resolved mutation with identity checks, not an overwrite.

`LocationEventPlanner.RULE_KEYS` becomes `["chance", "shootoutChance", "directShootoutChance"]`. `validateRules()` retains integer 0–100 checks. `plan()` rolls, in order: no action versus any action (`chance`), direct combat versus Event (`directShootoutChance`), then Event combat capability (`shootoutChance`) and weighted event selection. A direct result is `{arrival_action: "shootout", event_id: "", allows_shootout: true, resolved: false}`; `none` is immediately resolved.

`GeneratedLocationSession.parseSnapshot()` accepts versions 1–3 and normalizes older records as above. This is a domain-local migration: `SaveGame`'s top-level format does not need a bump solely for the added field because every previously valid payload still parses and migrates. `GeneratedLocations` and `TrailExpedition` continue serializing their own sessions. Tests must round-trip a format-2 pending Event, a resolved no-event chunk, and a format-3 pending direct Shootout through both owners and `SaveRestartVerify`, plus reject direct records carrying an event id or inconsistent flags.

#### 5b — Launch direct combat without an Event session

1. Add a small neutral request-builder helper that selects from `EncounterPoolData` for the current saved-anchor Zone and returns a validated `EncounterRequest`. Reuse the event resolver's pool-selection contracts rather than duplicating pool data or inferring encounters from a Location id.
2. Add `location_chunk` as a validated encounter source. Build `sourceId` from Location, chunk, and `direct_shootout`; capture `getShootoutOriginContext()` before launching.
3. After fade/arrival settling, a direct plan calls `SceneManager.launchShootout()` once. There is no EventPopup, choice, held Event result, or Event music/pause owner for this path.
4. Mark the direct chunk resolved only after launch acceptance. A rejected request/load leaves it pending and restores ordinary control without immediately relaunching in a signal loop; Continue may retry after full readiness.
5. Return through the existing exact static/expedition origin path. A resolved chunk does not launch again after victory, defeat, Flee, Vamoose, revisit, or restart, and duplicate results cannot resolve/pay/count twice.

Implement the builder as a pure-read helper with injected providers:

```gdscript
# Returns { success: bool, reason: String, request: EncounterRequest }.
static func build(
    session: GeneratedLocationSession,
    chunk: Vector2i,
    zoneId: String,
    sourceId: String,
    origin: Dictionary,
    encounterPools,
    zoneCatalog
) -> Dictionary
```

Inside `build()`, use `session.rngFor("location-chunk-encounter-v1", chunk)` and `encounterPools.selectEncounter(zoneId, rng, zoneCatalog)`. Propagate selection failure unchanged. Draw one subsequent nonnegative combat seed with `rng.randi()`, then call `EncounterRequest.make()` with the selected path, Zone, `source: "location_chunk"`, supplied source id/origin, and that seed. Return the request without calling SceneManager.

Split `LocationMapBase._offerLocationEvent(firstDiscovery)` into a planner/resume entry point and two dispatch methods:

```gdscript
func _startPlannedLocationEvent(state: Dictionary, pool: Dictionary, zoneId: String) -> void
func _startDirectChunkShootout(state: Dictionary) -> Dictionary
var _directShootoutRuntime: Dictionary = {}
```

The existing plan append/read rules remain in `_offerLocationEvent()`, which dispatches on `state.arrival_action`. `_startPlannedLocationEvent()` is the current `Events.start(request)` path. `_startDirectChunkShootout()` stores one runtime `{session_id, location_id, chunk, source_id}`, builds through the helper, then calls `SceneManager.launchShootout(request)`. Only `true` commits `markChunkArrivalResolved(chunk, "shootout")`; `false` clears the runtime marker and restores controls. It never calls `Events.start()`.

`canOfferLocationEvent()` additionally rejects nonempty `_directShootoutRuntime`, `SceneManager.hasPendingShootout()`, and `SceneManager.transitioning`. `_on_scene_changed_for_location_event()` must not resume a pending direct plan while SceneManager still owns a pending Shootout; this prevents the accepted launch/return signal from starting it twice. There is no special Shootout-result hook: the accepted launch has already resolved the chunk, and the existing origin restoration consumes the result normally.

#### 5c — Preserve Event behavior and review production balance

1. Keep the existing Event path's bounded choices, held outcomes, atomic rewards, journey modifiers, modal guards, and `location_event` source. Its encounter starts only after Continue accepts the terminal result.
2. Add deterministic planner cases for all three actions, encounter-capable and flavor-only Events, zero/100 boundaries, missing direct-encounter content, order independence, and seeded distributions. Do not assert placeholder balance numbers as permanent invariants.
3. Extend real scene coverage for direct static and expedition Shootouts, exact returns, rejected launch recovery, pending Continue, and no-repeat revisits. Run the existing held Event popup flow after the fade change.
4. Review every generation definition's knobs. Clearwater Grove initially opted out with 0/0; the WFC 5 review authored `50/25/0` on Clearwater Grove, and `ClearwaterGroveExpedition` inherits those shared knobs. Tune percentages from measured play rather than reinterpreting old fields; direct Shootouts remain disabled on Clearwater/Clearwater Grove expeditions and start at a small minority (10%) on Donnafolk Cave and West Field Mines.

**Proof:** `TestLocationEventPlanner`, `TestLocationEventFlow`, `TestGeneratedLocationSession`, `TestEncounterFlow`, `TestSaveGame`, `TestSaveRestart`, `TestExpeditionLocations`, `TestEventPopup`, and `TestContentLint`.

**Exit gate:** first discovery deterministically produces all three actions; direct combat needs no Event, Event combat requires acknowledgement, migration/restart preserves decisions, and failed or completed combat cannot relaunch unintentionally.

### WFC 6 — Integration, visual acceptance, and documentation close-out

1. Run the phase-affected generated-Location, event, encounter, expedition, save/restart, legacy-size, and content-lint suites. Finish with the unfiltered `RunAll` merge gate; do not use it as a per-edit smoke test.
2. Complete a 640×360 mouse/keyboard pass:
   - inspect all four camera edges, especially both bottom-row parities;
   - find every indicator on a multi-tile opening and cross repeatedly while holding movement;
   - compare cached and generation-delayed fades, and force a failed build recovery;
   - complete the before/after overview-map visual pass from WFC 3b, including entry-only, partial and full seeded Clearwater discovery, zoom/pan extremes, continuous ground/tree tile coverage and unclipped highlight markers;
   - explore at least three Clearwater Grove neighborhoods and Continue at the farthest;
   - observe no-action, flavor Event, Event-choice Shootout, and direct Shootout arrivals, including exact return and no repeats.
3. Update [Generated Location Polish](Generated%20Location%20Polish.md), [Events Implementation Plan](Events%20Implementation%20Plan.md), [Testing](../Testing.md), [Implementation Gaps](Implementation%20Gaps.md), and [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md) with landed behavior and actual results.
4. Move only proven WFC issue bullets to Fixed in [Issues](../../Issues.md). Remove the WFC Location Events backlog from [Features](../../Features.md) only after all three actions pass; the existing Events index entry remains. Do not rewrite unrelated user changes in either file.
5. Physical-controller acceptance follows the existing deferred-QA policy. No generation baseline is re-recorded unless generation content intentionally changes and the difference is reviewed.

**Exit gate:** all automated and non-controller visual checks pass, actual evidence is recorded, and Issues/Features no longer describe the verified work as open.

**WFC 6 close-out (2026-12-23).** The unfiltered `RunAll` merge gate passed all **121 tests** with exit 0. The phase-affected run included `ClearwaterGroveSceneTest` (77 chunks, 2,592 displayed cells, matching its recorded baseline, 74.87 s background completion, 0.027 s maximum post-load frame gap), `TestWFCCharacterization`, `TestGeneratedLocationExploration` (three real-player route crossings to `(-2, 1)` and Continue at the farthest chunk), `TestGeneratedLocationFlow`, `TestGeneratedLocationSession`, `TestLocationEventPlanner`, `TestLocationEventFlow`, `TestLocationOverviewMap`, `TestEncounterFlow`, `TestExpeditionLocations`, `TestLegacyGeneratedLocationSize`, `TestSaveGame`, `TestSaveRestart`/`SaveRestartVerify`, `TestContentLint` and `TestHerbReachability`. The non-controller 640×360 checks revalidated the four camera edges and both bottom-row parities, every multi-tile opening indicator with repeated held-movement crossings, cached and generation-delayed fades with failed-build recovery, entry-only/partial/full Clearwater overview coverage, and all three arrival actions (`none`, flavor Event, Event-choice Shootout, direct Shootout, exact returns and no-repeat revisits) through the generated scene/input suites plus the existing real-window captures recorded for WFC 1–3b. Physical-controller acceptance remains deferred QA. No generation baseline was re-recorded. `SaveRestartVerify` now compares restored active colliders with rendered in-grid blocking vegetation (out-of-grid padding trees are intentionally not instantiated), and the fresh-process generated Continue passes. [Issues](../../Issues.md) moved the proven WFC Locations bullets to Fixed and [Features](../../Features.md) removed the implemented WFC Location Events backlog while keeping the Events index entry.


## 4. File-level plan

### Add

| Path | Purpose |
|---|---|
| `UI/Locations/ChunkTransition.tscn` + `.gd` | Shared chunk-local fade/phase presentation |
| `Location/Entities/Chunk Entrance/LocationChunkEntranceIndicator.tscn` | Authored looping ground-opening animation |
| `Location/Location Generation/LocationEncounterRequestBuilder.gd` | Neutral deterministic canonical-pool request construction |
| `Tests/TestGeneratedLocationExploration.tscn` + `.gd` | Production multi-hop, uncached exploration and resume proof |
| `Tests/TestWFCCharacterization.tscn` + `.gd` | WFC 0 baseline for camera extents, scene hooks, planner capability, traversal and terrain dispatch |

### Modify

| Path | Planned change |
|---|---|
| `Location/Location Generation/Chunk Generation/ChunkGeometry.gd` | Complete playable-footprint bounds |
| `Location/Location Generation/LocationMapBase.gd` | Indicator rendering, fade sequencing, modal guards, direct-arrival dispatch |
| `UI/Locations/LocationOverviewGraph.gd` | View-scaled node/edge metrics and a top overlay pass for entry/current highlights |
| `UI/Locations/LocationOverviewDecorativeBackground.gd` | Overworld-tileset ground/tree TileMapLayer coverage with 60% seeded tree tiles |
| `UI/Locations/LocationOverviewMap.gd` | Full visual-extent fit/containment and overview presentation integration |
| `Location/Location Generation/LocationMap.gd` | Only traversal-driven scheduler corrections exposed by WFC 4 |
| All four generated Location `.tscn` roots | Authored indicator containers and shared ChunkTransition instance |
| `Location/Location Generation/LocationEventPlanner.gd` | Three-action deterministic planning and validation |
| `Location/Location Generation/GeneratedLocationSession.gd` | Format-3 action records, migration, strict resolution |
| `Data/Location Generation/*.gd` | Reviewed direct-action production knobs |
| `Events/EventOutcomeResolver.gd` or a shared extracted helper | Reuse canonical encounter-pool selection without Event-session coupling |
| `Shootout/EncounterRequest.gd` | Validated `location_chunk` source |
| `Globals/SaveGame.gd` and generated session owners | Format-3 audit/migration coverage without changing ownership |
| Existing WFC/event/save/encounter test suites | Independent regressions and production integration cases |

## 5. Focused commands during implementation

Use the project's Godot executable from the repository root and keep selections separate because plain runner fragments are ANDed:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- ChunkGeometry
godot --headless --path . --script res://Tests/RunAll.gd -- LocationMap
godot --headless --path . --script res://Tests/RunAll.gd -- LocationEvent
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- Save
godot --headless --path . --script res://Tests/RunAll.gd -- EncounterFlow
godot --headless --path . --script res://Tests/RunAll.gd -- ContentLint
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

The final integration phase uses unfiltered `RunAll` as the merge gate.

## 6. Completion criteria

- The playable camera rectangle stays aligned at 24×48 and 32×64, the tree-padding border covers closed edges, and every entrance corridor continues outward as ground with no exposed tileset seam.
- At 640×360 the explored-chunk overview reads clearly with entry-only, partial and full discovery: the Overworld ground/tree tilemap fills the clipped map without gaps, nodes and connecting edges remain distinguishable, and entry/current markers stay unclipped and on top.
- Every chunk entrance tile has one correctly aligned looping `LocationChunkEntrance` animation and no physical/gameplay side effect.
- Crossings fade out/in for about one second when cached, lock input throughout, place the player deterministically and safely, and recover from generation failure.
- Clearwater Grove supports ordinary multi-hop exploration and restart without abandoning neighborhood-only demand generation.
- First discovery may deliberately do nothing, open an Event, or immediately start a Shootout. An Event can start a Shootout only after its choices and acknowledgement.
- All arrival choices are deterministic, persisted, exactly once, and safe across revisit, failed launch, Continue, and static/expedition combat return.
- Relevant focused suites, content lint, final unfiltered `RunAll`, and the 640×360 review pass before the source backlog is closed.

