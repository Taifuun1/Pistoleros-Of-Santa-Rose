# Generated Location polish — high- and code-level design

**Status: scheduled implementation contract (revised 2026-12-14). Phases 0–1 are Bank Robbery B3.5a, Phase 2 plus production expedition authoring is B3.5b, and Phases 3–5 remain Phase E. B3.5a/B3.5b code is present. B3.5c-1 (descriptor-based expedition Continue), B3.5c-2 (required-border, safe-arrival and herb reachability with deterministic retries and real traversal), B3.5c-3 (complete result/source validation before atomic harvest), B3.5c-4 (stream-out/stream-in area reconciliation with same-id reseed rebuilds), B3.5c-5 (held result acknowledgement) and B3.5c-6 (executed entrance and stable-return checks) are fixed. The B3.5b production Clearwater Grove expedition slice and its B5 player-driven herb loop are accepted by the completed remediation gates. The persistent Trail status indicator and dedicated Clearwater Grove entrance art are implemented. No implementation in this document or the remediation plan is complete merely by being described.** The B3.5b Trail Return/join flow assumes the Lazysprings saloon building entrance repair from the [Bank Robbery Implementation Plan](Bank%20Robbery%20Implementation%20Plan.md) B3 item 11; the repaired door is now the production entrance. The [WFC Location Repair and Events Plan](WFC%20Location%20Repair%20and%20Events%20Plan.md) WFC 0–6 program closed out on 2026-12-23 with format-3 three-action generated-Location arrivals, repaired camera/indicator/fade/overview behavior and a passing 121/121 unfiltered `RunAll`; physical-controller acceptance remains deferred QA.

This document turns the Generated Location polish backlog into an implementation contract for WFC-generated Locations. It covers larger chunks, generation and revisit state, transition and camera fixes, an explicit Overworld exit, explored-chunk mapping, vegetation, passability and herb-picking minigames.

Related documents: [Bank Robbery Implementation Plan](Bank%20Robbery%20Implementation%20Plan.md), [Next Steps Implementation Plan](Next%20Steps%20Implementation%20Plan.md), [PlayerReveal](../PlayerReveal.md) and [Testing](../Testing.md).

## 1. Goals

1. Make generated chunks larger without multiplying startup work or reintroducing frame stalls.
2. Remove debug actors and fix repeated chunk-transition placement.
3. Keep the camera inside the active chunk.
4. Replace automatic Location-to-Overworld transitions with an explicit interaction.
5. Remember generated content and explored chunks across revisits and saves without serializing entire tile grids.
6. Add an abstract, decorative overview map of explored chunks.
7. Increase vegetation variety while keeping appearances deterministic.
8. Make paths readable, wider and reliably passable.
9. Add a reusable herb-picking minigame whose results integrate with Bank Robbery and, later, the shared resource economy.

## 2. Non-goals and ordering

- This is not another WFC solver rewrite. The conventional model/builder/solver and worker-pool solve already exist.
- Neighboring chunks do not need pixel-perfect matching border openings in this iteration; crossing remains a discrete transition.
- The overview is not a detailed terrain minimap, fast-travel screen or general Overworld fog-of-war system.
- Dynamic animals, Town NPC flavor and migration of every Bear Hunt/Gold Rush reward are separate work.
- Active minigames are not resumable saves.
- This document does not bypass the canonical Phase B–E order. The Bank Robbery Clearwater Grove expedition slice belongs to Phase B; ordinary resource ownership belongs to Phase D; broad visual/content polish belongs to Phase E.

## 3. Current-state findings that shape the design

| Area | Current implementation | Required consequence |
|---|---|---|
| Chunk dimensions | `WaveFunctionCollapse.gridSize` and `HelperVariables.locationChunkSize` both say `24×48`; `ChunkProcessor` also hardcodes `23`, `46`, `47`, `24` and `48` | Use one per-Location dimension source and shared geometry helpers |
| Determinism | WFC is seeded, but layout, post-processing, interactables and vegetation still use global `randomize()`/`randi()` | Seed the complete session, not only the solver |
| Scheduling | All 75 Clearwater Grove chunks are eventually generated | Generate the current chunk and nearby chunks on demand |
| Post-processing | The WFC solve already runs through `WorkerThreadPool`; command processing then reads generator/layout scene nodes and uses global RNG | Keep the solver contract and extract pure generation work into a worker-safe task |
| Chunk transitions | The player is placed directly on the destination border while new exit areas are active | Use inward validated arrival and a transition lock |
| Camera | `PlayerLocationActor.tscn` has a zoom-2 `Camera2D` but no limits | Recalculate limits after every chunk display |
| Overworld exit | The origin-chunk top border automatically loads the Overworld at hardcoded chunk `#8#18`, tile `(26,62)` | Use an interactable and existing Overworld return state |
| Apple pie actor | Debug `LocationActor` instances with `ApplePie.png` are present in generated production scenes | Remove the instances and unused navigation/render glue |
| Vegetation | `DynamicSprite.init()` picks a random sprite whenever a chunk is displayed | Record sprite identity in chunk state |
| Interactables | They are freed on use, but source data can respawn them on revisit | Assign stable ids and commit depletion |
| Paths | Border connections carve one-cell paths; weighted A* makes trees and grass equally cheap | Prefer existing ground and apply an explicit clearance pass |
| Herb minigame | The retired `HerbGathering.*` prototype was a 30-second click-target payout prototype (global RNG, direct expedition/session-point writes). **Retired in B3.5b:** replaced by Clean Cut with a persistent-source result contract. |

`SceneManager` adds a scene before calling `initScene(context)`. Generated-location startup must therefore defer generation until after context application. A generated Location is checkpoint-ready only after its chunk, player and camera are initialized.

## 4. Target architecture

```text
Location data
  ├─ chunkSize, layout rules, archetypes, vegetation, herbs
  └─ session seed
          |
          v
GeneratedLocationSession
  ├─ logical layout and connections
  ├─ current/discovered chunks
  ├─ harvested interactable ids
  ├─ persisted chunk event plans/resolution
  └─ runtime chunk-state cache
          |
          v
Demand-based chunk scheduler
  └─ current chunk + immediate neighbors
          |
          v
Worker task: WFC solve + pure-data post-processing
  ├─ seeded noise and archetype selection
  ├─ border selection and route carving
  ├─ path-clearance validation
  ├─ vegetation records
  └─ interactable records
          |
          v
Main-thread chunk renderer
  ├─ terrain, vegetation, interactables, exit
  ├─ safe player placement
  ├─ camera limits
  └─ discovery notification
          |
          ├────────> Location overview map
          └────────> Herb interactable -> minigame -> reward owner
```

The **logical chunk graph** determines physical connectivity. The **overview projection** only draws that graph with visual offsets. Free-flow map presentation must never change which chunks connect.

## 5. Generated Location sessions and persistence

### 5.1 Session and chunk contracts

Add a pure-data `RefCounted` class:

```gdscript
class_name GeneratedLocationSession
extends RefCounted

var formatVersion: int
var locationId: String                 # Static or expedition-runtime Location id.
var definitionId: String               # Authored generation data, not the runtime id.
var inputSetId: String                 # Shared WFC model/input set.
var instanceId: String
var sessionSeed: int
var chunkSize: Vector2i
var layoutChunks: Array[Vector2i]
var currentChunk: Vector2i
var discoveredChunks: Dictionary        # Vector2i -> true, persisted.
var harvestedInteractableIds: Dictionary # String -> true, persisted.
var chunkEventStates: Dictionary        # Vector2i -> { arrival_action, event_id, allows_shootout, resolved }, persisted.
var chunks: Dictionary                  # Vector2i -> chunk state, runtime cache.
```

Format 3 adds the persisted per-chunk arrival action: `none` (resolved immediately), `event` (a nonempty event id) or `shootout` (empty id and `allows_shootout = true`). Format-2 records migrate without changing outcomes (nonempty event id → `event`; resolved empty id → `none`) and format-1 snapshots import with an empty map. Plans are append-only and resolution is a one-time pending-to-resolved transition through `markChunkArrivalResolved()` (`markChunkEventResolved()` remains the Event wrapper). Missing `events` rules on a generation definition disable Location actions there. Clearwater Grove, Donnafolk Cave, West Field Mines and the shared Bank Robbery Clearwater Grove expedition definition author validated rules: Clearwater Grove (and inherited by ClearwaterGroveExpedition) `50/25/0`, Donnafolk Cave `100/100/10` and West Field Mines `35/25/10` for `chance/shootoutChance/directShootoutChance`. The planner rolls `chance`, then direct combat (`directShootoutChance`), then Event combat capability (`shootoutChance`) and weighted Event selection. The entry chunk is always event-free: the planner returns a resolved no-action result there and the map neither records nor offers an arrival action. The arrival sequence settles the displayed chunk, sensors, `_resumeReady` and `ACTIVE` before offering an action: only first discovery of a later chunk plans a new record; a pending record resumes without rerolling; resolved and deliberately empty records never reopen. Active Location events and pending direct Shootouts block border crossings, overview, harvest, Journal and interaction until resolved. Event actions resolve after the shared Event popup commits or an accepted Event-choice Shootout launches; direct Shootouts select from the canonical saved-anchor Zone `EncounterPoolData` via `LocationEncounterRequestBuilder`, use `EncounterRequest` source `location_chunk`, open no Event popup, resolve only after `SceneManager.launchShootout()` accepts, and restore the exact session, chunk and player position through the existing generated origin context.

A runtime chunk record becomes:

```gdscript
{
    "tiles": Dictionary, # Vector2i -> semantic tile id
    "openBorders": Dictionary,
    "arrivalTiles": Dictionary, # border name -> validated safe arrival; runtime only
    "generationType": String,
    "vegetation": [
        {
            "id": String,
            "tile": Vector2i,
            "kind": String, # tree | bush | flower
            "sprite": String,
            "blocking": bool,
        }
    ],
    "interactables": {
        "stable-source-id": {
            "tile": Vector2i,
            "type": String,
            "definitionId": String,
            "herbId": String, # Authored herb id; empty for non-herb types.
            "harvested": bool,
        }
    },
}
```

`GeneratedLocationSession` owns deterministic reconstruction and runtime caches. It does not render nodes, write saves directly or grant rewards.

### 5.2 Ownership

- Add `Globals/GeneratedLocations.gd` for ordinary static generated Locations.
- Static sessions use stable ids derived from the canonical Location id.
- Bank Robbery expedition sessions are owned by the existing `TrailExpedition` service. It supplies them to the Location scene and serializes them with expedition state.
- Never save the same expedition session through both the static generated-Location owner and the expedition owner.
- `Locations.currentLocation` remains compatible with existing String-based WFC scene resolution; generated session identity is additive context, not a replacement Location value type. Runtime Location ids are not generation-data or WFC-input paths.
- An expedition Location descriptor saves its runtime `locationId`, authored `definitionId`, shared `inputSetId`, generated session and Overworld chunk/tile anchor. The Overworld reconciles these descriptors after initialization, chunk streaming and expedition changes without adding permanent manifest entries or duplicating areas.
- `SceneManager` receives the generation definition/session as explicit `wfc_location` context. A unique expedition id must never be interpolated into a resource path to infer its definition or input set.

### 5.3 Saved and derived state

Save only:

- Session/instance id, runtime Location id, generation definition id and shared input-set id.
- Session seed and chunk dimensions.
- Generated logical layout, or a layout version from which it can be rebuilt.
- Current and discovered chunks.
- Harvested interactable ids.
- Resume position and resume chunk.
- For expedition descriptors only, the deterministic Overworld chunk/tile anchor and the parent expedition identity.

Do **not** save full WFC tile dictionaries, scene nodes, textures, RNG objects, resources, border sensors, cached vegetation or active minigame state.

Vegetation and interactables must be regenerated identically from:

```text
sessionSeed + instanceId + chunkPosition + generationVersion
```

Use a separate local `RandomNumberGenerator` for layout, post-processing, vegetation and interactables. Remove global `randomize()`, `randi()` and `randf()` from these paths. Sort candidate tiles before seeded selection so dictionary iteration order cannot alter results.

### 5.4 Resume integration

Extend the `wfc_location` resume context with:

```gdscript
{
    "generatedSessionId": String,
    "currentChunk": Vector2i,
    "playerPosition": Vector2,
}
```

`LocationMap.initScene()` stores the context, and generation starts through `call_deferred()` so it cannot read stale Location state during `_ready()`.

A chunk is checkpoint-ready only after:

1. Its terrain and entities are displayed.
2. The player has been placed safely.
3. Camera limits are installed.
4. Discovery state is updated.

`SceneManager` must not capture a generated Location while it is still waiting for its first chunk.

### 5.5 Bank Robbery inputs, layouts and departure

The three Bank Robbery Clearwater Grove expedition Locations **reuse Clearwater Grove's existing input scenes and WFC model**:

- `Location/Location Generation/Clearwater Grove/Inputs/ClearwaterGroveInput1.tscn`
- `Location/Location Generation/Clearwater Grove/Inputs/ClearwaterGroveInput2.tscn`
- `Location/Location Generation/Clearwater Grove/Inputs/ClearwaterGroveInput3.tscn`

Do not clone these inputs and do not author a second biome input set for B3.5b. One shared `ClearwaterGroveExpedition` definition extends Clearwater Grove's production generation configuration and generated layout for all three expedition Locations. The Locations differ only by runtime Location id, generated session id and Overworld anchor; they have no per-location generation definition or per-location herb identity. Every chunk spawns all three trail herbs with rarity-driven counts from `HerbData.gd`: Bee Balm (common) 4–6, St. Johns Wort (uncommon) 2–4 and Yarrow (rare) 1–2. Runtime Location id, input-set id, session/instance id and Overworld anchor are separate data; none is inferred by formatting another id into a resource path. The former per-location definition aliases were removed; every Clearwater Grove expedition Location uses this shared definition, and the Journal displays every one as Clearwater Grove without numbering.

The Clearwater Grove expedition Locations use **32×64** chunks and Clearwater Grove's production configuration and generated 75-chunk layout; the former small authored layouts and per-location aliases were removed.

Author a validated candidate set of nearby Overworld anchors in the three chunks surrounding Lazysprings — north `8#16` tile `(32,58)`, south `8#18` tile `(32,6)` and east `9#17` tile `(6,32)` — never in the town's own chunk. A Lazysprings departure while `raise_robbery_funds` is available deterministically samples three anchors without replacement and saves the selected descriptors. Departure preflight must validate all three definitions/sessions before starting the Trail or changing scenes; a failure cannot leave a half-started expedition. The Overworld creates and removes areas from expedition state, including after save/Continue and chunk streaming. The generated Locations never enter `OverworldMapData.tres`; while the expedition is active the Journal map draws temporary Clearwater Grove expedition markers from their saved anchors, and the markers disappear at Trail end.

**Departure conditioning (documented behavior, easy to misread).** The expedition is seeded only for a Lazysprings departure while `raise_robbery_funds` is available and no expedition is active; every other departure is an ordinary Trail start with no message. Debug milestones that already completed the fund (`funds_raised`, `join_ready`, `joined`, …) therefore seed nothing, and a second departure while an expedition exists is refused silently. Use `--debug-quest=bank_robbery:planned` (fund still open) when testing the trail.

**Discoverability and entrance art (implemented).** Each dynamic Overworld entrance uses `Assets/Icons/ClearwaterGroveIcon.png` in its `FloatingIcon`, drawn above the map (z 20, scaled). The static Clearwater Grove POI instead uses the generic manifest-Location diamond in `MapTab`; active expedition Locations are a separate case: `MapTab._refreshExpeditionMarkers()` draws temporary round-green glyphs from descriptor anchors, not generic quest badges or permanent Location markers. The Overworld entrance icon and Journal glyph remain separate.

**Expedition area lifecycle (implemented).** `removeFarawayObjects()` leaves expedition areas to `reconcileExpeditionLocations()`. Reconciliation creates only descriptors whose anchors are in the kept chunk set, streams areas out and back with the chunks, stores descriptor signatures and rebuilds same-id changes without duplicates. Entrances include both tile/body diamonds; a newly created entrance under the returning player stays disarmed until the player leaves, then re-arms. `TestExpeditionLocations` covers the anchors, `ClearwaterGroveIcon.png` texture, marker geometry, real player-body overlap, stream round trips and stable return.

**Trail status indicator (implemented).** `UI/Trail Status/TrailStatusIndicator.*` uses `Assets/Icons/OnTrailIcon.png` and lives in `SceneManager`'s layer 4 below the Journal/vendor layers. It is visible only while `Locations.isOnTrail()` is true and refreshes only from `trailStateChanged`/`isOnTrail()`, never scene presence or expedition state. `TestTrailStatus.tscn` proves the SceneManager-owned indicator hides Off Trail, shows on departure, stays visible through a non-town Location and hides on Town entry.

**Lazysprings saloon access:** the B3.5b Trail Return/join flow enters the saloon through the saloon-building door at `(294, 266)`. The Bank Robbery plan's B3 item 11 replaces the placeholder General Store vendor door there with the `SceneDoor` to `Lazysprings Saloon` and removes the temporary `Entities/SaloonEntrance` at `(150, 43)`. Do not build the join flow around the spawn-edge placeholder.

## 6. Larger chunks and generation budgeting

### 6.1 Initial dimensions

Use **32×64 tiles** for the first larger-chunk pass:

- 2,048 cells per chunk.
- Approximately **1.78×** the current 1,152-cell area.
- Large enough to be noticeable without jumping directly to four times the solver and rendering workload.

Keep Clearwater Grove's existing 75-chunk logical layout initially. This isolates size/performance changes from a separate map-size redesign. The Bank Robbery Clearwater Grove expedition Locations also use Clearwater Grove's production 75-chunk layout at 32×64; no smaller authored layout is retained.

### 6.2 Single dimension source

Add to each `Data/Location Generation/*.gd` definition:

```gdscript
var generationVariables = {
    "chunkSize": Vector2i(32, 64),
    "entryChunk": Vector2i.ZERO,
    "entryBorder": "top",
    # Existing tileset/vegetation data.
}
```

Remove the duplicated runtime dimension sources `WaveFunctionCollapse.gridSize` and `HelperVariables.locationChunkSize`. Pass `chunkSize` explicitly to the solver, generation/post-processing, gameplay A* construction, bounds checks, border transforms, camera bounds and tests.

Derive border coordinates instead of hardcoding them:

```text
right edge       = chunkSize.x - 1
bottom two rows  = chunkSize.y - 2 and chunkSize.y - 1
bottom halfway   = chunkSize.y - 2 or chunkSize.y - 1, following existing parity rules
entry x          = chunkSize.x / 2
```

### 6.3 Demand-based scheduling

Replace “eventually generate every layout chunk” with:

1. Generate the entry/resume chunk first.
2. Once displayed, queue its existing logical neighbors.
3. On entering a chunk, prioritize it if not ready, then queue its neighbors.
4. Do not generate distant, undiscovered chunks merely because a generator is idle.

Keep `CONCURRENT_CHUNK_GENERATORS = 1` until profiling supports increasing it.

### 6.4 Worker-side post-processing

Extract pure generation work from `ChunkProcessor.gd` into a `RefCounted` post-processor. The worker task should produce the complete chunk-state record; the main thread should only instantiate and render it.

Worker inputs must be immutable or task-local:

- WFC model.
- Logical neighbor set.
- Chunk dimensions.
- Primitive command/definition data.
- A task-local RNG.
- A duplicated `FastNoiseLite` resource with a task-local seed.

Do not mutate shared noise resources or read scene nodes from worker code.

## 7. Chunk-transition and camera fixes

### 7.1 Transition state machine

Replace direct `Area2D.body_entered → changeChunk()` behavior with:

```text
ACTIVE
  -> REQUESTED(direction, destination)
  -> WAITING_FOR_GENERATION
  -> COMMITTING
  -> ACTIVE
```

Only one request may exist. While waiting or committing:

- Pause player movement.
- Ignore further border signals.
- Do not create another transition request.
- Keep the current chunk visible until the destination is ready.

### 7.2 Safe arrival

Separate initial display from border-crossing display:

```gdscript
func showInitialChunk() -> void
func showArrivalChunk(direction: Vector2i) -> void
```

For a crossing:

1. Determine the arrival border from the opposite side of the crossing.
2. Read that border's halfway tile.
3. Move inward by two tiles.
4. Validate that the tile is walkable and within the playable grid.
5. If invalid, find the nearest valid tile through a deterministic bounded search. A valid arrival is a walkable interior tile with at least two walkable cardinal neighbours, so a fresh seed can never place the player in a one-tile pocket; the whole-chunk fallback uses the same clearance rule. Once the displayed chunk's physics bodies have synchronized, initial and crossing placement also reject any candidate that overlaps the player's collision shape. Generation records the nearest safe arrival inside the validated border component for each opening; the runtime prefers that recorded tile and still applies the physics check. **B3.5c-2 implements this recorded-arrival half and its validation.**
6. Place the player before enabling destination border sensors. Each sensor occupies the first tile outside its authored opening and uses that tile's own isometric diamond, so the player can trigger it while crossing the logical border. Border authoring reads the owning session's `layoutChunks`, including legacy authored layouts, and crossing requests validate the authored opening and destination rather than requiring the player's center to remain inside the grid after it has crossed the border.
7. Keep the transition lock until the player is inside the grid and outside all border sensors.
8. Unpause only after sensor state has settled on a physics frame.

Use thin outward-crossing sensors rather than broad areas around the arrival tile. A timeout must never be the mechanism that makes placement correct.

### 7.3 Camera limits

After each chunk display:

1. Calculate the playable tile footprint using the actual `TileMap.map_to_local()` transform.
2. Include all corners and staggered-row parity, not just `(0,0)` and `(width-1,height-1)`.
3. Expand by the half-tile footprint.
4. Convert the resulting world-space bounds to integer camera limits.
5. Apply them to `$Entities/Actors/PlayerActor/Camera2D`.
6. Reset camera smoothing when changing chunks so it cannot drag from the previous chunk's bounds.

The limits use playable tile geometry, not the tops of tall tree sprites. Trees may visually overlap the edge without expanding the camera into empty space.

Terrain presentation renders playable semantic cells plus the bounded out-of-grid padding. Generation forces all non-opening padding cells to semantic trees; its terrain renders as forest, while the carved outward opening corridors keep their ground semantic and render as continued ground beyond the camera edge. The non-opening top/bottom rows and side columns inside the grid also become semantic trees before route construction; chosen open-border tiles stay clear for crossings. `recordVegetation()` keeps in-grid boundary cells as blocking tree-kind records. `ChunkGeometry.playableWorldBounds()` continues to own the playable camera bounds, and the enforced forest border extends behind that rectangle without blocking rendered entrance paths.

## 8. Explicit Overworld exit and apple-pie cleanup

### 8.1 Generated Location exit

Add `GeneratedLocationExit`, extending `LocationInteractable`, with:

- Prompt: **Leave Location**.
- A floating arrow using the existing interaction presentation.
- Placement just inside the entry chunk's entry border.
- No automatic `body_entered` scene change.
- No hardcoded Overworld coordinates.

On activation:

```gdscript
Locations.enterOverworld()
HelperFunctions.changeScene("overworld")
```

The existing Overworld autoload already records the exact entry position and reseeds `spawnChunk`/`spawnTile`; that remains the return source of truth.

The entry border must not also receive an automatic chunk-crossing sensor. Other origin-chunk borders continue to lead to logical neighbor chunks.

Tests must prove that returning does not immediately re-enter the Location.

### 8.2 Remove debug pathfinding content

From Clearwater Grove, Donnafolk Cave and West Field Mines:

- Remove the `LocationActor` instance and its unused ext-resources.
- Remove the production apple-pie `AnimatedSprite2D`/navigation setup.
- Remove render-time `AI/Pathfinding` initialization if no production consumer remains.
- Remove the `LocationActor` special case from `LocationMapBase.resetChunk()`.

Keep the standalone A* test sandbox. `Actors/Location/LocationActor.*` can remain for future actor work unless a final reference audit shows it is entirely obsolete.

Add `LocationInteractionDirector`, a minigame `CanvasLayer` and the overview-map layer to each generated Location scene.

## 9. Vegetation variety and memory

### 9.1 Data-driven archetypes

Extend each generation archetype with vegetation rules rather than encoding “all type-2 tiles become one of four trees” in `LocationMapBase`.

Example for Clearwater Grove:

```gdscript
"vegetation": {
    "treeChance": 55,
    "bushChance": 20,
    "clearingChance": 25,
    "flowerChance": 8,
    "treeSprites": ["Birch1", "Birch2", "Birch3", "Birch4"],
    "bushSprites": ["Bush1", "Bush2", "Bush3", "Bush4"],
    "flowerSprites": [
        "FlowerSmallBlue", "FlowerSmallPink",
        "FlowerSmallYellow", "FlowerSmallViolet"
    ],
}
```

Initial behavior:

- **Trees:** blocking, revealable, existing tall-sprite treatment. Generated and authored trees both use `OutdoorObject`; the generated node stays exactly at `map_to_local(tile)` for tile identity and the Birch sprite uses offset `-36`. Blocking trees preserve the original generated-tree `ConvexPolygonShape2D` point cloud from offsets `(0, 0)`, `(-1, -1)`, `(-1, 0)` and `(-1, 1)`, translated by half a positive isometric X tile-axis vector and half a tile height downward to center its bounding box on the recorded tile's ground surface. On the 24×12 stacked-isometric map, the resulting hull is the diamond `(0, 0)`, `(-12, 6)`, `(0, 12)`, `(12, 6)`. Every blocking tree retains an active collider; there is no route-dependent shape scaling, circular trunk approximation or collider disabling.
- **Bushes:** small bushes are decorative; selected large bushes may block only outside required corridors. Both use the shared `+3 px` ground-contact line so their visible bases match the player's drawn feet.
- **Clearings:** semantic tree tile becomes ground; no outdoor object is instantiated.
- **Flowers:** non-blocking decorative sprites on eligible ground tiles.
- Forest, sparse forest and lake archetypes use different weights rather than duplicating the same table.

Caves and mines retain their own mushroom/rock identities instead of inheriting grassland vegetation.

### 9.2 Recording and rendering

Generate vegetation records once during post-processing. A renderer consumes `kind`, `sprite`, `tile` and `blocking`; it never calls random functions.

This replaces random selection inside `DynamicSprite.init()` for generated vegetation. Existing uses of `DynamicSprite` outside this pipeline need not change.

Apply the existing reveal group/material setup to blocking trees, large bushes and non-herb interactables. Small ground flowers and persistent herb interactables do not receive reveal materials so the herbs remain fully visible beside the player.

### 9.3 Interactable placement and depletion

- Assign each interactable a stable id based on session, chunk and tile.
- Sample eligible tiles without replacement.
- Exclude border arrivals, required path tiles, blocking vegetation and other interactables.
- **B3.5c-2:** sample only from the validated gameplay component reachable from the chunk's required openings; Clearwater Grove expedition definitions grow missing reachable capacity deterministically before placement. Every tree keeps an active collider using the original point-cloud hull centered on its recorded tile; traversal never requires disabling collision or assigning route-specific shapes. A failed capacity/connectivity attempt retries purpose-seeded post-processing (maximum four) and then surfaces an error.
- Store selected positions in chunk state.
- Do not free the world interactable merely because its minigame opened.
- Remove/deplete it only after the reward owner accepts the result.
- Cancelling or failing to launch leaves it available.
- Revisiting a chunk filters out harvested ids.

## 10. Passable and readable paths

### 10.1 Decision

Use **post-WFC route and clearance processing**, not another WFC constraint pass. Noise weights may tune archetype density later, but noise alone cannot guarantee connectivity or actor clearance.

### 10.2 Shared geometry

Add a pure `ChunkGeometry` helper for:

- Grid bounds.
- Staggered/isometric gameplay neighbors.
- Border coordinates.
- Walkability semantics.
- Deterministic nearest-walkable-tile search.

Use it from post-processing and tests. Keep WFC's four-direction pattern propagation separate from gameplay's isometric adjacency.

Initial semantic rules:

```text
Ground (1): walkable
Water (0): normally blocked, expensive to carve through
Trees (2): normally blocked, moderately expensive to clear
Walls (3): blocked and not carvable by the ordinary route pass
```

### 10.3 Route selection and clearance

Change weighted A* costs approximately to:

```text
Existing ground: 1
Trees/bushes:    4
Water:           8
Walls:           excluded
```

This prefers existing clearings without preventing necessary connections.

After choosing each required route:

1. Carve its centerline to ground.
2. Apply a small clearance brush so each route tile has sufficient walkable neighbors for a two-cell-thick throat.
3. Favor the lateral side with fewer additional tiles to clear.
4. Preserve the selected border openings and arrival tiles.
5. Do not widen every open area or clear the whole forest.

After all routes and vegetation are placed, validate:

- Every open border connects to every other required open border.
- The initial/resume spawn is walkable.
- Every herb/minigame interactable is reachable.
- No blocking vegetation occupies a required route or arrival tile.

Generation should retry deterministically with `seed + attempt` if validation fails, then surface a test-visible error rather than silently accepting an inaccessible chunk.

## 11. Explored-chunk overview map

### 11.1 Presentation

Add a dedicated `LocationOverviewMap` overlay, separate from the Journal Overworld map.

- One small rectangle, diamond or biome icon per discovered chunk.
- Current chunk highlighted.
- Entry/Overworld-exit chunk marked.
- Connections drawn only between discovered logical neighbors.
- Undiscovered chunks and edges leading to them are not revealed.
- Opening starts fitted to discovered content; **Center** focuses the current chunk.
- Reuse `MAP_ZOOM_IN`, `MAP_ZOOM_OUT` and `MAP_CENTER_PLAYER`.
- Add `TOGGLE_LOCATION_MAP`, initially bound to **M** and a standard gamepad map button.
- `ui_cancel` closes the overlay.
- While open, player movement, border transitions, interactions and Journal activation are blocked.

### 11.2 Discovery semantics

Discovery is recorded only after a chunk is successfully displayed:

- Initial entry discovers the entry chunk.
- Resume discovers only chunks already stored in the session.
- Generation alone never reveals a chunk.
- Merely standing near a border does not reveal its destination.

### 11.3 Free-flow projection

Add a pure `LocationOverviewProjection`:

```text
basePosition = logicalChunk * chunkSpacing
visualOffset = seededOffset(instanceId, logicalChunk)
mapPosition  = basePosition + visualOffset
```

Start with offsets around ±20% of chunk spacing. This creates a hand-drawn/free-flow appearance while preserving topology and preventing excessive drift. Cache positions per session and recompute only when a new chunk is discovered.

### 11.4 Decorative background

Use the requested grasslands/Overworld-tree treatment as **map decoration only**:

- Overworld `OverworldTileset.tres` ground and tree tiles rendered through the same y-sorted isometric `TileMapLayer` configuration as the Overworld (`tile_size 24×12`, `texture_region_size 24×48`); the Grasslands source supplies ground tiles and tree tiles on 60% of seeded cells.
- The tilemap translates in sync with graph panning and maintains a sliding filled cell window so the visible clip stays covered while dragging.
- Tree object sprites are removed for now; only the Overworld tileset tiles are drawn.
- Graph markers retain contrasting outlines and highlight colors against the raw tilemap.
- The shared `Assets/UI/UI.tres` theme styles the panel, labels and buttons.
- No gameplay collisions, reveal shaders, actors or actual WFC chunks.
- No global RNG when the map opens.

At 640×360, the map must remain legible with only the entry chunk and with the full current Location discovered. Ground coverage stays continuous, node/edge/highlight sizes scale with zoom, and entry/current markers draw above all nodes.

## 12. Herb-picking minigame options

### 12.1 Existing scope reference

| Minigame | Scope |
|---|---|
| Mining | 17 seconds; 18 clickable rocks; durability, particles, collectible physics; ~100-line controller plus ~236-line object |
| Robbing | 20 seconds; moving click targets, collectibles, spawn/despawn timers; ~175-line controller plus ~218-line object; has an automated simulation |
| Panning | 60 seconds; consumes collected materials, breakable objects, random valuable drops |
| Dodging | ~383 lines; 11 projectile patterns and chained attacks |
| Hunting | 20 seconds; ~533 lines; player movement, shooting, bears, projectiles, pelts |
| Gathering | 40 seconds; ~774 lines; maze, A*, three enemy behaviors, loot and power-ups |

Herb picking should initially match **Robbing or less**, not Bear Hunt Gathering.

### 12.2 Option A — Clean Cut, recommended

A focused timing game:

1. A close-up herb shows three or four highlighted cutting points in sequence.
2. A cutter marker sweeps across a short timing track.
3. The player clicks or presses `INTERACT` inside the highlighted cutting band.
4. Each cut scores poor/good/perfect.
5. After the final cut, the overlay shows herb name, quality and gathered quantity.

**Initial scope:**

- Four cuts.
- Maximum roughly three seconds per cut.
- Approximately 8–12 seconds of play plus a short result panel.
- One 240×240 scene and a ~150–220-line controller.
- The scene mirrors the other Minigames: a centered 240×240 `TextureRect` using `Assets/Herb Picking/CuttingBackground.png` and the shared `Assets/UI/UI.tres` theme, with the title, herb close-up, track, bands, marker and both text rows authored as scene nodes. The controller only assigns the herb-driven texture/name and moves the bands and marker.
- Presentation polish (Phases 1–4 implemented): the title shows the plant display name only and is centred, the bar draws a green good window with an inset yellow great window, the marker uses a contrasting near-white, and the interaction helper/cut counter are gone. The first cut waits behind a 3-2-1 opening countdown (0.5 s per digit) with a static marker. Each cut spawns a quality label from the hit position that rises and fades, tinted by the bar; good/perfect hits fire a one-shot particle burst at the hit point; the completed bar fades out with that burst instead of snapping off. The held result hides the static close-up and counts the harvest in the middle as soon as the last cut lands, with a per-herb pulse and accumulating herb icons (a refused commit cancels it), showing no waiting text before the owner answers. The close-up and every accumulated icon use the herb's single-frame `closeUpTexture`; the two-frame `worldAnimation` sheet is only for the world plant. See [Clean Cut Polish Implementation Plan](Clean%20Cut%20Polish%20Implementation%20Plan.md).
- Reuse Golden Alexander/world herb art initially; bands and cutter guides can be UI shapes.
- Mouse and existing `INTERACT` keyboard/controller input use the same command path.

**Initial result balance:**

```text
base quantity = 4
quality bonus = 0–8
total yield   = 4–12
```

At an average of eight units, the 200-unit Bank Robbery fund requires about 25 successful plants, rather than nearly 100 low-yield repetitions. This is starting balance data, not a new quest rule; simulate and adjust it against exploration time.

### 12.3 Option B — Root Trace

The player guides a small knife/cursor around a root shape, staying inside a broad channel and avoiding two or three marked root forks.

- 12–20 seconds.
- Approximately 250–350 lines including cursor control and hit testing.
- More tactile and less arcade-like than Clean Cut.
- Requires careful controller cursor tuning and custom close-up art.
- Higher risk of frustrating repeated gathering.

### 12.4 Option C — Right Plant, Right Part

Each round displays a target leaf/flower silhouette and six plants. The player selects the matching mature plant, then makes one timing-based pick. Three rounds complete the harvest.

- 10–15 seconds.
- Approximately 180–250 lines.
- Closest to Robbing's target-selection complexity.
- More visual/identification gameplay and less timing pressure.
- Needs enough distinct herb art to prevent ambiguous matches.

### 12.5 Recommendation

Implement **Clean Cut** for Bank Robbery, keeping the result contract generic enough to add Root Trace or Right Plant later as alternate herb-minigame definitions. Do not implement all three in the first pass. B3.5b replaces the retired `HerbGathering.*` payout prototype: migrate its domain tests/references, then retire the prototype rather than maintaining two herb games or retaining its direct expedition/session-point writes.

## 13. Herb minigame and reward contract

### 13.1 Minigame API

```gdscript
signal finished(result: Dictionary)
signal cancelled
signal resultDismissed

func configure(config: Dictionary) -> void
```

Configuration:

```gdscript
{
    "sourceId": String,
    "sessionId": String,
    "herbId": "golden_alexander",
    "questId": "bank_robbery", # Empty for ordinary gathering.
    "seed": int,
    "baseYield": 4,
    "maximumQualityBonus": 8,
}
```

Result:

```gdscript
{
    "sourceId": String,
    "sessionId": String,
    "herbId": "golden_alexander",
    "questId": "bank_robbery",
    "quality": int,
    "quantity": int,
    "resultSeed": int,
}
```

The minigame:

- Owns only presentation, timing, input and result calculation.
- Uses an injected/local RNG.
- Emits `finished` exactly once.
- Does not write Party inventory, `Party.money`, `Locations.minigamePoints`, quest funds or expedition state.
- Allows cancellation before completion without consuming the plant.
- Holds the owner-accepted/refused result with its herb name, bounded quality/quantity and an acknowledgement prompt. A separate one-shot `resultDismissed` (INTERACT, mouse or `ui_cancel`) is the only event that closes the overlay and resumes control; dismissal never grants again.

### 13.2 Commit path

The Location passes the result to the active harvest/reward owner:

- **Bank Robbery:** validate On-Trail eligibility and an unharvested source, append quest-tagged loot to pending Trail Return loot, and mark the source harvested in one synchronous, idempotent command. **B3.5c-3:** the command consumes the complete Clean Cut result, verifies its exact fields/types, owning session/quest, generated source record and herb id, deterministic source seed, quality bounds and `baseYield + quality`, then commits loot and depletion atomically.
- **Ordinary herbs:** remain unavailable until the Phase D shared resource owner exists; then route to `ItemCatalog.resources`/Party inventory.
- **No eligible owner:** refuse to launch or return `gathering_unavailable` without consuming the plant.

A repeated result for the same `sourceId` returns `already_harvested` and grants nothing. Trail Return conversion remains the only path from quest loot to the Bank Robbery fund. Until acknowledgement, the Location keeps the player paused, blocks chunk transitions and Journal activation, and keeps the single-result overlay open; refused commits leave the plant available and present a readable refusal.

## 14. File-level plan

### 14.1 Add

| Path | Purpose |
|---|---|
| `Globals/GeneratedLocations.gd` | Static session ownership, snapshots/reset |
| `Location/Location Generation/GeneratedLocationSession.gd` | Seeds, layout, discovery, depletion, runtime chunk cache |
| `Location/Location Generation/Chunk Generation/ChunkReachability.gd` | B3.5c-2 shared gameplay adjacency and required-border/arrival/source reachability |
| `Location/Location Generation/Chunk Generation/ChunkGeometry.gd` | Shared grid/border/neighbor helpers for the later generalized geometry pass |
| `Location/Location Generation/Chunk Generation/ChunkPostProcessor.gd` | Pure worker-safe post-processing |
| `Location/Entities/Interactable/GeneratedLocationExit.*` | Explicit Overworld exit |
| `Location/Entities/Interactable/HerbInteractable.*` | Persistent proximity herb interaction |
| `Minigames/Herb Picking/HerbPicking.*` | Clean Cut minigame |
| `Data/Herbs/HerbData.gd` | Herb presentation, yield, rarity tiers and rarity-driven chunk spawn-count definitions |
| `Data/Location Generation/ClearwaterGroveExpedition.gd` | One shared Clearwater Grove expedition definition extending Clearwater Grove's production configuration/layout; every expedition Location uses it and the former per-location aliases are removed |
| `UI/Locations/LocationOverviewMap.*` | Overview overlay |
| `UI/Locations/LocationOverviewProjection.gd` | Deterministic graph layout/projection |
| `Tests/TestGeneratedLocationSession.gd` | Seeds, snapshots, discovery, depletion |
| `Tests/TestChunkReachability.gd` | Shared gameplay adjacency, component and safe-arrival validation |
| `Tests/TestHerbReachability.tscn` | Production-definition herb source reachability across deterministic seeds |
| `Tests/TestChunkPostProcessor.gd` | Geometry, paths, vegetation, validation |
| `Tests/TestGeneratedLocationFlow.tscn` | Crossing, camera, exit, resume |
| `Tests/TestExpeditionLocations.tscn` | Departure descriptors, dynamic Overworld lifecycle, generated entry/return and reseeding |
| `Tests/TestLocationOverviewMap.tscn` | Reveal, rendering, input and layout |
| `Tests/TestHerbPicking.tscn` | Timing, results, cancellation, idempotent commit |

### 14.2 Modify

- `Location/Location Generation/LocationMapBase.gd` and `LocationMap.gd`: session-driven rendering, transition state machine, discovery, safe placement, camera and deferred initialization.
- `Location/Location Generation/LocationGeneration.gd`: worker-side solve plus pure post-processing.
- `Chunk Generation/ChunkProcessor.gd` and `ChunkProcessorBase.gd`: extract pure logic; remove fixed dimensions and global RNG.
- `Chunk Generation/WFCChunkGenerator.gd`: accept explicit dimensions/session seed.
- `Wave Function Collapse/WFCSolver.gd`: no algorithm change; seed from the generated instance.
- `Nodes/AStar/AStar.gd` and `Globals/HelperFunctions.gd`: explicit dimensions and shared gameplay neighbors.
- All three `Data/Location Generation/*.gd` files: dimensions, archetype vegetation and herb data.
- All three generated `.tscn` scenes: remove debug actor/navigation; add interaction, minigame and map layers.
- `Globals/Locations.gd`: generated resume metadata.
- `Nodes/Scene Manager/SceneManager.gd`: explicit generated definition/session context and waiting for generated `resumeReady` before checkpointing.
- `Globals/SaveGame.gd`, `NewGameCoordinator.gd` and `project.godot`: static session save/reset registration, save migrations and expedition/resume cross-reference audits.
- `Globals/TrailExpedition.gd`: saved Location descriptors/sessions/anchors, deterministic departure construction and one atomic harvest-plus-depletion command; no duplicate static session save.
- `Location/Entities/Trail/TrailDeparture.gd`: preflight and seed the Bank Robbery expedition only for the eligible Lazysprings objective without leaving a partial departure on failure.
- `Overworld/Overworld.gd`: reconcile dynamic expedition Location areas across initialization, chunk streaming and expedition end; enter/return with explicit session context and no manifest entries.
- `HerbGathering.*`: migrate references/tests to Clean Cut and retire the prototype; do not preserve its direct economy writes as a second path.
- `Tests/TestTrailExpedition`, `TestSaveGame`, `TestSaveRestart`, `TestLocationResume`, `TestNewGameReset`, `TestContentLint` and `TestBankRobberyContent`: extend for the new session, expedition and production-content contracts.
- `Actors/Location/PlayerLocationActor.tscn`: only if camera configuration is moved into the scene rather than applied entirely by the map.

### 14.3 Documentation updates as implementation lands

- `Docs/Features.md`: index this document instead of duplicating the detailed backlog.
- `Bank Robbery Implementation Plan.md`: reference Clean Cut and its quantity/result contract.
- `Next Steps Implementation Plan.md`: reference this design from Phase B herb work and Phase E generated-content work.
- `Testing.md`: add suites and record actual runs when implemented.
- `Implementation Gaps.md`: mark items complete only as their code lands.
- `PlayerReveal.md`: document the vegetation renderer's reveal behavior.

## 15. Implementation order

### B3.5a — Generated Location foundation (Polish Phases 0–1)

**Phase 0 — Characterization**

- Extend the existing WFC integration and Clearwater Grove scene tests at the current 24×48 size; do not create a parallel solver harness.
- Capture deterministic WFC output, post-processing/border shapes, vegetation/interactable placement, current transition behavior and generation timings.
- Preserve the existing WFC solver and worker-pool contract.

**Phase 0 status: implemented 2026-12-10.** Characterization was added to the two existing suites; no parallel solver harness exists.

- `WFCIntegrationTest` compares 30 real Clearwater Grove solves at 24×48 with `Tests/WFCChunkBaseline.json`: pattern count, tile-id range and a per-chunk tile digest, plus the measured solve time. The fixture is recorded on the first run and compared afterwards; delete it to record a new baseline after an intended solver change.
- `ClearwaterGroveSceneTest` compares the whole production scene with `Tests/ClearwaterGroveSceneBaseline.json`: every logical chunk's tile digest, tile-type counts, open-border shape and halfway tile, the entry-chunk display (decorative sprites, placed interactables, exit sensors) and one real automatic border crossing. The existing initial-chunk timeout, 30-second background budget and 0.1-second frame-gap gate are unchanged.
- Both fixtures compare through canonical strings, so JSON number formatting cannot produce a false difference. Recorded timings are documentation, not assertions.
- Both suites pin the global RNG for the run (after `LocationMap._ready()` calls `randomize()`), and the scene test stops the debug navigation timer for reason 1 below.

Captured baseline (headless, one machine):

| Measurement | Value |
|---|---|
| Characterized chunk size | 24×48, from both `WaveFunctionCollapse.gridSize` and `HelperVariables.locationChunkSize` |
| Unique WFC patterns | 56 |
| Solver time per 24×48 chunk | 270–320 ms |
| Logical layout | 76 chunks: `(0, 0)` plus 75 expansions |
| Initial chunk display | 0.7–0.9 s |
| All chunks generated | 21–24 s |
| Max post-load frame gap | 0.025–0.039 s |
| Out-of-grid padding tiles per chunk | 416, in the band `x ∈ [-2, 25]`, `y ∈ [-4, 51]` |
| Entry-chunk display | 711 decorative tree sprites, 10 placed Golden Alexander interactables, 4 exit sensors |
| First crossing | `right` from `(0, 0)` into `(1, 0)`, arriving on the left border tile `(0, 35)` |

Findings recorded for the later phases; none of them is fixed by this characterization:

1. **Generation only repeats when nothing else draws from the global stream.** `Actors/AI.gd` calls `randi()` from a 3-second `Timer` for the debug `LocationActor`; with that timer running, two runs of the same scene differed in 66 of 76 chunk records. The scene test stops the timer so the characterization isolates the generation pipeline; removing the glue belongs to Phase 1.
2. **The global stream must be pinned** because layout, post-processing, interactable placement and vegetation all read the global RNG, and nothing in the pipeline is session-seeded yet.
3. **Vegetation identity is decided at display time** by `DynamicSprite.init()`, so a chunk record carries no sprite identity and re-displaying a chunk re-samples its Birch sprites. The out-of-grid padding ring is rendered as trees too.
4. **Interactable descriptors accumulate per generator instance.** `LocationGeneration.interactables` is never cleared, so the nth chunk a generator handles carries n authored entries (1–26 observed across the three generators) and displaying a late chunk would sample every accumulated entry. The authored `count: [3, 13]` also yields 3–15 placements because the decomposition uses `randi() % count[1] + count[0]`.
5. **Arrival is on the border, not inward.** A crossing places the player on the destination border's halfway tile. The entry chunk forces a top border although the layout has no chunk above it, and that border therefore remains an automatic Overworld exit to chunk `(8, 18)`, tile `(26, 62)`.

**Phase 1 — Correctness and session foundation**

- Remove apple-pie actors and obsolete production navigation glue from all three generated Locations; retain the standalone A* sandbox.
- Add generated sessions, explicit definition/input-set identity and local RNG ownership. Record current vegetation/interactable selections even before Phase E adds decorative variety.
- Add static session ownership, versioned persistence/migrations and New Game reset. Expedition sessions remain exclusively expedition-owned.
- Fix deferred scene initialization and block checkpoints until terrain, player, camera and discovery are ready.
- Implement the transition state machine, inward validated arrival, camera limits and explicit Overworld exit using the recorded return position.

**Phase 1 status: implemented 2026-12-10.** The exit gate is covered by automated suites.

- **Sessions.** `GeneratedLocationSession` (pure data) owns the seed, layout, discovery, harvested ids and the runtime chunk cache, with versioned export/import and strict snapshot validation. `Globals/GeneratedLocations.gd` owns static sessions only, refuses ids an active expedition owns and is a versioned save domain (`generated_locations`, save format 6) with New Game reset.
- **Determinism.** Every generation draw comes from `session.rngFor(purpose, chunk)` (layout, definition type, post-processing, vegetation, interactable placement) and the solver is seeded from the session seed. `LocationMap` no longer calls `randomize()` and the debug navigation actor/AI timer is gone, so a session reproduces chunk-for-chunk across runs.
- **Recorded content.** Each chunk record now carries `vegetation` (stable id, tile, kind, sprite, blocking) and `interactables` (stable source id → tile/type/name/definitionId). Rendering consumes those records through the shared `OutdoorObject` scene and never draws random values. Interactable placement samples in-grid ground tiles without replacement, keeps the border bands clear and no longer accumulates across chunks of one generator.
- **Readiness and resume.** Generation starts through `call_deferred()` after `initScene(context)` stores the context. `resumeReady` is emitted only after terrain, player, camera limits and discovery; `SceneManager` waits for it before checkpointing a `wfc_location` and skips a checkpoint whenever the scene is not ready. The resume context carries `generatedSessionId` and `currentChunk`.
- **Transitions.** One-request state machine (`ACTIVE → WAITING_FOR_GENERATION → COMMITTING → ACTIVE`), session-authored openings with thin first-outside-tile sensors disabled while not active, inward arrival two tiles from the opposite border with deterministic fallback search, placement validated against ground, the playable grid and the player's actual collision shape, and the lock released only after the sensors settle.
- **Camera.** Limits are computed from the four corners of the playable tile footprint at `map_to_local()` plus the half-tile footprint, and smoothing is reset on every display.
- **Overworld exit.** `GeneratedLocationExit` replaces the hardcoded entry-border transition; no automatic border leads out of a generated Location.
- **Content cleanup.** The debug `LocationActor`, `AI/Pathfinding`/`NavigationRegion2D`/`Timer` and the apple-pie navigation glue are removed from Clearwater Grove, Donnafolk Cave and West Field Mines; each scene now carries the `LocationInteractionDirector`.
- **Coverage.** `TestGeneratedLocationSession` (seeds, snapshots, ownership), `TestGeneratedLocationFlow` (deferred init, checkpoint readiness, 20 crossings, camera, discovery, depletion, explicit exit, Continue into the recorded chunk), plus real-restart session/resume proof in `TestSaveRestart`/`SaveRestartVerify`, reset proof in `TestNewGameReset` and save-domain/migration proof in `TestSaveGame`. The Phase 0 fixtures were re-recorded for the new pipeline: 77 generated chunks, 406 recorded tree sprites and 4 interactables in the displayed entry chunk, and arrivals two tiles inside the destination border.

Remaining for Phase E: none inside the implementation contract. The overview projection, overlay, discovery/arrival signals, modal ownership, generated-scene instancing and seeded clipped decoration are implemented; physical-controller acceptance remains deferred QA. B3.5c-2 already covers required-border, safe-arrival and herb-source reachability on Clearwater Grove's production layout and generated entry neighborhood.

**Exit gate:** deterministic regeneration, safe repeated crossings, correct camera/Overworld return, persisted discovery/depletion and a real-restart Continue that never captures an uninitialized generated Location.

### B3.5b — Bank Robbery Clearwater Grove expedition slice (Polish Phase 2)

- Author one shared Clearwater Grove expedition definition extending Clearwater Grove's three existing inputs/WFC model, production configuration and generated layout; do not clone the inputs or configuration. It spawns all three trail herbs with rarity-driven counts in every Clearwater Grove expedition Location, and all three Locations use 32×64 chunks with the production 75-chunk layout.
- Extend expedition state with saved descriptors/sessions/anchors and versioned migration. Preflight and seed three Locations from the eligible Lazysprings Trail departure.
- Reconcile dynamic Overworld areas across chunk streaming, save/Continue and expedition end; enter with explicit definition/session context and return to the exact entrance. Never add Journal/map-manifest entries.
- Enter the repaired Lazysprings saloon building door for the post-Trail join; the temporary spawn-edge saloon door is not part of the production flow.
- Add persistent herb interactables and Clean Cut. Migrate the existing payout-prototype tests, then retire `HerbGathering` rather than maintaining two games.
- Route one bounded result through the expedition's synchronous pending-loot/depletion command. Cancellation/failed launch leaves the plant available; duplicates pay nothing. Mark cleared only when all authored sources are depleted.
- Validate initial/resume spawn and every herb's reachability with the current route pipeline. Full two-cell clearance and decorative vegetation variety remain Phase E.
- Test duplicate completion, cancellation, restart, Off-Trail refusal, stream-safe lifecycle, reseeding and the complete Trail Return/join flow.
- Do not add an ordinary herb economy before Phase D.

**Phase 2 status: code present and B3.5b accepted as of 2026-12-14.** B3.5c-1 fixed expedition Continue with descriptor-based scene resolution and in-process/fresh-process scene proof. B3.5c-2 fixed generated herb reachability with shared gameplay adjacency, deterministic post-processing retries, validated arrivals/sources and real player traversal. B3.5c-3 validates the complete Clean Cut result against the generated source before one atomic loot/depletion commit. B3.5c-4 streams dynamic areas out and back with exact once-only reconstruction and rebuilds same-id descriptor changes. B3.5c-5 holds accepted/refused results until explicit acknowledgement and blocks Journal/transition access meanwhile. B3.5c-6 executes the real-body entrance probe and the 30-physics-frame stable-return gate.

- **Shared inputs, one generated production definition.** `Data/Location Generation/ClearwaterGroveExpedition.gd` extends `ClearwaterGrove.gd`, sharing its WFC input set/model, generation configuration and generated 75-chunk layout; all three expedition Locations use this one definition and one shared scene (`Location/Location Generation/Clearwater Grove Expedition/ClearwaterGroveExpedition.tscn`). It overrides only the runtime definition id and `ensureInteractableCapacity`, inherits Clearwater Grove's `50/25/0` event rules, and every chunk spawns all three trail herbs with rarity-driven counts (`bee_balm` common 4–6, `st_johns_wort` uncommon 2–4, `yarrow` rare 1–2). Each Location keeps a unique internal runtime id (`ClearwaterGroveExpedition1..3`) for sessions and anchors, while the Journal shows Clearwater Grove without numbering; the former per-location aliases were removed. `TrailExpedition` seeds each session with the production layout from the session seed, so save/Continue keeps a valid layout snapshot; archived sessions from older layouts are accepted as-is.
- **Descriptors and sessions.** `TrailExpedition` (state format 2) saves one descriptor per Clearwater Grove expedition Location (`location_id`, `definition_id`, `input_set_id`, `session_id`, `anchor_chunk`, `anchor_tile`, `scene_path`) plus the expedition-owned session snapshots. Session seeds derive from the expedition seed; a fresh departure reseeds anchors/sessions and never reuses cleared state. Version 1 payloads still import (descriptor-less legacy shapes).
- **Departure preflight.** `ClearwaterGroveExpeditionPlan` authors the candidate anchors near Lazysprings and samples them without replacement from the departure cycle seed. `TrailDeparture` preflights the three definitions/sessions only for an eligible Lazysprings departure while `raise_robbery_funds` is available, starts the Trail and installs the expedition; a failed seed rolls the Trail back and leaves the party in Town.
- **Dynamic Overworld lifecycle.** `Overworld.reconcileExpeditionLocations()` spawns one area per saved descriptor at its deterministic anchor while the chunk is streamed, streams areas out with their anchors, rebuilds same-id descriptor changes, removes areas when the expedition ends or reseeds, and re-adds them after streaming/save-Continue. Each area carries a visible entrance marker and both tile/body diamonds; a newly created entrance under the player stays disarmed until the player leaves it, preventing automatic re-entry on return. Nothing enters the map manifest, and the Journal map draws temporary herb markers from the saved anchors. Entry passes the explicit definition/input-set/session/scene context; `SceneManager` honours the explicit scene path instead of formatting a runtime id into a path.
- **Persistent herbs and Clean Cut.** Generated herb records render as `HerbInteractable` proximity targets. Activating one opens `Minigames/Herb Picking/HerbPicking.tscn` (four seeded, bounded cuts; base 4 + 0–8 quality). The plant is untouched until `TrailExpedition.commitHerbHarvest()` accepts the result and depletes the stable source in one synchronous command; cancellation or a refused result leaves it. Duplicate results return `already_harvested` and pay nothing. A Location is marked cleared only after every authored source in every generated chunk is depleted.
- **Retired prototype.** `HerbGathering.*` is deleted; its test was migrated to Clean Cut + the harvest command. No ordinary herb economy was added (Phase D).
- **Coverage and its limits.** `TestHerbPicking`, `TestExpeditionLocations`, `TestOverworldMapTab`, `TestTrailExpedition`, `TestBankRobberyContent`, `TestSaveGame` and restart/reset suites cover substantial domain behavior. B3.5c-1 now proves the descriptor scene path and a new scene after Main Menu Continue and a real restart. B3.5c-2 adds the generated-seed reachability sweep, required-boundary/arrival validation and real player traversal through every Clearwater Grove expedition Location. B3.5c-3 covers the full valid/malformed result matrix and atomic duplicate-safe commit. B3.5c-4 moves the real Overworld player out of every anchor chunk and back, proving stream-out, uniquely reconstructed areas and same-id reseed replacement. B3.5c-5 proves the committed/refused result remains readable, blocks movement/Journal/transitions and closes once on real confirmation without another payout. B3.5c-6 executes the real-body overlap probe and proves the 30-physics-frame return remains on the Overworld at the exact entrance with complete entrance geometry and no automatic re-entry.

Remaining for Phase E: none inside the implementation contract. The overview projection, overlay, discovery/arrival signals, modal ownership, generated-scene instancing and seeded clipped decoration are implemented; physical-controller acceptance remains deferred QA.

**Exit gate (met 2026-12-14):** the intended chain is Lazysprings departure → three explorable Clearwater Grove expedition Locations → Clean Cut → save/restart → exact Overworld return → Trail Return → fund completion and join through the repaired saloon entrance, with no duplicate payout, stranded area or carried-over cleared state. B3.5c-1 fixed the Continue/save-restart leg, B3.5c-2 fixed required-border/arrival/source reachability with real player traversal, B3.5c-3 fixed full result/source validation and atomic depletion, B3.5c-4 fixed stream-out/stream-in reconciliation and same-id reseed replacement, B3.5c-5 fixed readable result acknowledgement and modal control, and B3.5c-6 executes the entrance/stable-return gates. The canonical suites pass; the B3.5c remediation is complete.

### Phase E — Larger chunks and worker isolation (Polish Phase 3)

- Parameterize dimensions while still testing 24×48.
- Move pure post-processing into the worker task with task-local RNG/noise and no scene-node reads.
- Switch to demand-based current/neighbor generation.
- Move to 32×64 and compare startup/frame-gap benchmarks. This is not a B3.5b prerequisite.

### Phase E — Paths and vegetation (Polish Phase 4)

- Add weighted routes, two-cell clearance and deterministic reachability retries.
- Add deterministic trees/bushes/clearings/flowers through data-driven archetypes.
- Verify exact vegetation reproduction after revisits and restart, and update PlayerReveal authoring/documentation.

### Phase E — Overview map and visual pass (Polish Phase 5)

- Add discovery-only projection and overlay.
- Add seeded free-flow offsets and decorative grassland/tree background without exposing undiscovered topology.
- Complete 640×360 mouse/keyboard checks; physical-controller acceptance remains subject to the existing deferred QA policy.

**Phase 5 status: implemented 2026-12-17.** `UI/Locations/LocationOverviewProjection.gd` projects only discovered layout chunks, bounds each seeded offset to 20% of logical spacing, exposes canonical discovered-neighbor edges, caches by discovery signature and keeps a separate decoration seed. `Tests/TestLocationOverviewProjection.gd` pins a cross-process fixture covering entry-only/full bounds, instance separation, hidden topology and deterministic rebuilds. The reusable `UI/Locations/LocationOverviewMap.*` overlay now draws entry-only, partial and full 77-chunk graphs at 640×360 with fit, zoom, pan, center and close behavior. `GeneratedLocationSession.chunkDiscovered` emits only for newly persisted discovery, `LocationMapBase.chunkArrived` refreshes current highlighting after a committed arrival, and resume restores only persisted discovery. `LocationMapBase` now owns overview entry/pause/crossing/harvest/Journal gating and `LocationInteractionDirector` suspends while the modal is open; `TOGGLE_LOCATION_MAP` is bound to M and controller button 7. Clearwater Grove, Donnafolk Cave, West Field Mines and the shared Clearwater Grove expedition scene instance the overlay, and `LocationMap` binds it after session resolution for static, legacy and expedition sessions. A clipped `LocationOverviewDecorativeBackground` now fills an authored y-sorted `TileMapLayer` with Overworld Grasslands ground and tree tiles (matching the Overworld template's `OverworldTileset.tres` configuration), using a session-seeded deterministic selection with tree tiles on 60% of cells; the layer follows graph panning and keeps a sliding filled cell window covering the clip. It reads no discovery, layout or generation RNG and regenerates only for a session change. External tree sprites are removed for now, the tilemap has no modulate, and the modal uses `Assets/UI/UI.tres`. Automated 640×360 entry/partial/full, zoom/pan/center/close, record-invariance and cross-process decoration checks pass; physical-controller acceptance remains deferred QA. **WFC 3b visual repair (2026-12-23):** the decorative background uses an authored y-sorted `TileMapLayer` with `Tilesets/OverworldTileset.tres` (matching the Overworld template configuration) filled with Grasslands ground and tree tiles, with tree tiles on 60% of seeded cells and no modulate; it translates with graph panning and keeps a sliding filled cell window covering the clip; tree object sprites are removed for now; graph node/edge/highlight metrics scale with zoom so full discovery stays separated and edges remain visible; entry/current highlights draw in a top pass; full marker extents participate in fit padding; the modal uses `Assets/UI/UI.tres`. The decoration cross-process fixture was intentionally re-recorded for the session-seeded tile selection; projection positions are unchanged.

## 16. Acceptance and verification

### 16.1 Automated coverage

- All generated cells and border tiles stay inside their derived bounds.
- The same session seed produces identical layout, chunk tiles, vegetation and interactables regardless of generation order.
- Every required border pair, spawn and herb is reachable over a seeded sample of chunks.
- Twenty repeated crossings in every direction produce exactly one transition each and no accidental second crossing.
- Arrival tiles are walkable, inward and outside active transition sensors; if the border band is entirely forest/water, the nearest walkable interior tile is used instead.
- Herb anchors stay in the three chunks surrounding Lazysprings, never the town chunk, and every anchor is walkable.
- Camera limits update correctly at zoom 2 on every border; playable terrain stays inside the grid and the rendered tree-padding band covers the camera rectangle with carved outward opening corridors.
- Overworld exit activates only through `INTERACT`, returns to the actual entrance and does not immediately re-enter.
- Vegetation and harvested state survive chunk changes, Location re-entry and a real process restart.
- The shared Clearwater Grove expedition definition resolves the existing Clearwater Grove input set and production layout, every Clearwater Grove expedition Location spawns all three trail herbs within their rarity-driven chunk counts, and no copied input set or permanent manifest/Journal entry is authored.
- Departure seeds exactly three saved descriptors; Overworld initialization, chunk streaming and save/Continue never duplicate them, and Trail completion removes them before a fresh expedition reseeds.
- Expedition areas survive chunk crossings (not freed by `removeFarawayObjects()`), and every active anchor has a visible, interactive Overworld marker.
- Active expedition Locations draw temporary Journal map markers from their saved anchors, and the markers disappear at Trail end.
- The persistent Trail indicator always matches `Locations.isOnTrail()` across departure, Town entry and Trail end.
- Overview reveals only entered chunks and never leaks undiscovered topology.
- Clean Cut produces bounded deterministic results, emits once and never directly changes money, points, inventory or quest funds.
- Cancelled/failed herb interactions do not deplete the plant; duplicate results cannot pay twice.
- Larger-chunk generation preserves the existing post-load frame-gap target or records an explicitly reviewed new baseline.

### 16.2 Commands after implementation

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Herb
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- LocationOverview
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

For the implemented Phase 0 characterization, the focused selections are:

```bash
godot --headless --path . --script res://Tests/RunAll.gd -- WFC
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

Delete `Tests/WFCChunkBaseline.json` or `Tests/ClearwaterGroveSceneBaseline.json` to re-record that baseline after an intended generation change; a failing comparison prints the changed chunks and the fixture to delete.

Run only the suites affected by the current stage; plain runner fragments are ANDed, so the focused commands are deliberately separate. The unfiltered `RunAll` remains the CI/merge gate.

### 16.3 Manual 640×360 pass

- Cross every border repeatedly, including while holding movement toward the next border.
- Approach all four camera extremes.
- Leave through the interactable from more than one generated Location.
- Compare vegetation before and after repeated chunk visits.
- Walk all main routes and several side routes with the actual player collision shape.
- Open the overview with one, several and all chunks discovered.
- Complete Clean Cut with mouse and keyboard/controller bindings and verify result readability.
- Confirm the On/Off Trail indicator flips at departure and Town entry and always matches `Locations.isOnTrail()`.
- Find all three herb entrances near Lazysprings through their Overworld markers and the Journal map's "Clearwater Grove" markers, enter each, and confirm the entrances survive walking across a chunk border and back.

## 17. Risks and mitigations

| Risk | Mitigation |
|---|---|
| A hardcoded 24×48 coordinate survives resizing | Use explicit dimensions everywhere and add 24×48 compatibility tests before switching to 32×64 |
| WFC stays deterministic but decoration does not | Remove global RNG from the complete generation path and compare complete chunk-state snapshots |
| Shared noise resources race between workers | Give each task its own duplicated noise resource and seed |
| Larger post-processing stalls rendering | Run pure post-processing in the worker and generate only current/neighbor chunks |
| Safe arrival still overlaps a sensor | Use inward placement, thin outward sensors and a physics-settled transition guard; test held movement |
| Decorative vegetation blocks a required route | Generate routes before blocking decoration and run final reachability/clearance validation |
| A herb pays twice or respawns | Use stable source ids and one idempotent reward-plus-depletion command |
| Session data is duplicated between owners | Static Locations and expeditions have disjoint session ownership and save contracts |
| Overview decoration exposes hidden chunks | Build nodes and edges from discovered state only; decoration uses an unrelated visual seed |
| Free-flow map positions become unreadable | Bound offsets to a fraction of spacing and test fit/center at 640×360 |
| Gathering 200 units becomes repetitive | Start with 4–12 yield, measure successful plants and total expedition time, then tune data rather than adding minigame complexity |

## 18. Resolved design decisions

1. Initial larger chunk size is **32×64**, with the existing Clearwater Grove logical chunk count preserved for the first comparison.
2. Generation is demand-based, prioritizing the active chunk and its neighbors.
3. Chunk appearance is deterministic from session metadata; full tile grids are not serialized.
4. Clean Cut is the first herb-picking minigame; Root Trace and Right Plant, Right Part are alternatives, not additional first-pass scope.
5. Herb results are economy-agnostic and committed by the active expedition/resource owner.
6. Path improvements happen after WFC through weighted routing and clearance, not through a second solver constraint system.
7. Overview free-flow positioning is visual only and cannot alter logical connectivity.
8. Bank Robbery B3.5a implements Polish Phases 0–1; B3.5b implements Phase 2 plus production expedition authoring. Phases 3–5 remain Phase E and do not block the first playable herb loop or B4.
9. All three Clearwater Grove expedition Locations reuse Clearwater Grove's existing three input scenes, WFC model, production generation configuration and generated layout. They share the single `ClearwaterGroveExpedition` definition and spawn all three trail herbs with rarity-driven chunk counts; their runtime Location ids, session ids and saved Overworld anchors are distinct, and inputs/configuration are not cloned.
10. All three Clearwater Grove expedition Locations use Clearwater Grove's production layout at 32×64 in Phase E; the former small authored layouts and per-location aliases were removed.
11. Clean Cut replaces the existing `HerbGathering` payout prototype. The production plant persists until one external owner atomically accepts loot and depletes its stable source; ordinary herb resources remain Phase D.
