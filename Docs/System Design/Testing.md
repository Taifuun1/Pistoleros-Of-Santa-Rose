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
- `TestSaveGame.tscn` is that suite's canonical invocation (D0): `TestSaveGame.gd` follows the `Node`/`_ready()` scene pattern, so its assertions execute with project autoloads and report a real exit code instead of aborting during `--script` compilation. `TestItemGeneration.tscn`, `TestCutsceneState.tscn` and `TestUserSettings.tscn` use the same canonical scene form; `TestVendorNavigation.tscn` remains the scene form and the dead interactive `ItemGenerationTest` block was removed.
- Each child's output is captured under the project's user-data directory in `runall/<Test>.log`, echoed after completion, and then removed on a best-effort basis.
- A test that exceeds its script or scene timeout is killed and counted as a failure.
- `RunAll` exits nonzero when any discovered test fails or times out.

`Tests/SaveRestartVerify.tscn` and `Tests/PrologueResumeVerify.tscn` are deliberately not named `Test*`. They are second-process verifiers launched with prepared save state by `TestSaveRestart` and `TestPrologueFlow`, so the runner must not execute them independently.

Automated in-tree tests return nonzero when they fail. The unregistered scenes listed below remain manual or interactive and therefore do not gate `RunAll` or CI.

## Coverage by subsystem

The central suite discovers `Tests/Test*.gd` scripts and corresponding scenes. This table is the quick ownership map; suite names are listed rather than duplicating their assertion details.

| Subsystem | Suites | Primary coverage |
|---|---|---|
| Combat rules | `TestTurnOrder`, `TestTargeting`, `TestActs`, `TestDamage`, `TestCylinders`, `TestEffects`, `TestRodeos`, `TestEnemyAI`, `TestEncounters`, `TestMoveGrants` | Initiative, positions and squeeze movement, act legality/costs, damage and cylinders, effects, Rodeos, enemy scoring, encounter definitions and Move grants. `TestEncounters` covers pure Party player-team projection, custom columns, rejection of malformed/empty formations, explicit authored exceptions and the two-member tutorial team. `TestActs` also proves attack-ability on-hit effects (bleed on a hit, none on a Miss), `target: "self"` effect routing, the four production Gunslinger Moves, the production `Draw`/`Claw` Moves and the Phase C effect-bearing Items and equipment-granted Moves. `TestEffects` applies every production item/Move effect payload; `TestCylinders`/`TestTargeting` cover per-weapon Magazine/range lookup and family fallbacks. |
| Combat scenes | `TestEncounterFlow`, `TestEncounterMetrics`, `TestShootoutTurnTiming`, `TestShootoutLoot`, `TestShootoutSceneFlow`, `TestMultiTargetFlow`, `TestShootoutUI`, `TestShootoutFocus`, `TestAnimationSequencer`, `TestMoveGrantFlow`, `TestFlairs` | Launch/return routing, seeded measurement, turn timing, overflow acknowledgment, effect-death cleanup, Flee and natural-wipe Vamoose routing, one-shot return cleanup, target sets, act UI, focus motion, animation sequencing and pre-transition Flair pools/timing/launch locking/failed-load cleanup. `TestEncounterFlow` proves a custom selected four spawns at its formation columns while the benched fifth stays out; `TestEncounterMetrics` runs full recruited party formations and replays the re-recorded four-member baselines. |
| Party, inventory and equipment | `TestInjury`, `TestLoot`, `TestInventory`, `TestBeltOwnership`, `TestEquipmentStats`, `TestItemGeneration`, `TestCharacterSheet`, `TestPartyRoster`, `TestPartyLineup`, `TestTrailState`, `TestTrailStatus`, `TestVamooseFlow` | Injury lifecycle, loot, inventory atomicity, belt reservations, stat projection, per-weapon item generation/base-stat rolls, character data, roster/actor unification (weapon base ids, one `Data/Actors` source, import cannot pin definitions or disarm a member), the four-slot formation, canonical refill, archived departure/rejoin, ownership across current/archived stores, Trail gates/HUD and retreat routing. `TestCharacterSheet` covers per-stat contribution parity/order, fractional resistance units, weapon-family/base-damage provenance, 18-path stat art and all tooltip rows including unavailable values. |
| Progression | `TestProgression` | The authored progression table and its validation teeth, the derived level/rarity/band, the Party level push, projected item rarity, encounter band propagation, import normalization and New Game reset. |
| Resources and minigames | `TestResourceEconomy`, `RobbingTest`, `TestBearHunt` | D1 resource catalog content/stack limits/icons, static herb sprites, Bank Robbery herb assignments, Rose Quartz production, separate gold identities, attempt validation teeth, Off-Trail refusal, all-or-nothing capacity with retry, duplicate/new-attempt semantics, 4+1 stack splitting and Robbing collectible scoring/conservation. D2 input validation, all-or-nothing split-stack consumption and insufficient-stock refusal, real Panning input consumption with one-time settlement, Trail Return rock/soil zero-value cleanup, mixed/both-gold conversion, rewards-screen resource lines and pre-vendor offer. `TestBearHunt` simulates real Hunting, Gathering and Dodging scoring, end conditions, session points, On-Trail pelt conversion and scene cleanup. `TestSaveGame`/`TestSaveRestart`/`SaveRestartVerify` cover format-9 migration/rollback, the version-8 Party formation default and custom formation/archive persistence across a fresh process, plus format-8 `poker` domain migration and exact resource stacks/Party money after a real Panning attempt. |
| Poker economy, rules and presentation | `TestPokerRules`, `TestPokerEconomy`, `TestPokerPresentation`, `PokerHandTest`, `PokerFlowTest` | Positional small 2/big 4 blinds and clamping, clockwise rotation skipping inactive seats, progression hand cap enforcement in turns and raise controls, all-in automatic board progression without repeated solvent-actor selection, AI sweep next-Town reset, production saloon entry/exact return, Party transfer/settlement/cancellation/bust conservation, Party-wallet-seeded flow, settled Poker persistence across restart, dealt-card-back Town mapping/red fallback, preservation of the authored `CardDeckRed2.png` deck sprite and reveal restoring the face; `PokerHandTest` covers five-card flush selection and rejection of four suited cards while retaining four-card straight flushes; D4 adds shuffle/deal phase blocking with two ordered plays of the six-frame `CardDeckRedShuffle.png` sheet and static `CardDeckRed2.png` restoration, action-feedback actor/color/outline/0.75 s lifetime/semi-transparent backdrop and one-popup blocking, 55 px chip-stack values/up-to-2 px overlap/pulse/unchanged-stack preservation plus compressed 30-chip containment, fixed 180×55 `Player`/`Total` caption-and-amount indicators left of their piles with unchanged chip rects across amount/denomination changes, and no shared-card/bottom-UI layout shift, rank-forming pair/two-pair selection and highlights without kickers, fixed Player 3 info width keeping its cards in place across Money/Bid changes, a concise single-line large outlined board winner/hand line with no losers/total/winnings labels, direct winner-money count-up, explicit on-board Deal Again/Leave acknowledgement, 55 px board-result enclosure above the shared cards, card-return cleanup without leaks, and the 640×360 Fold-left/Hands-Help-right layout with exactly-once fold action. |
| Economy, vendors and secrets | `TestVendors`, `TestVendorStock`, `TestVendorData`, `TestVendorContent`, `TestVendorUI`, `TestVendorNavigation`, `TestVendorPersistence`, `TestNewspaper`, `TestDiscovery`, `TestSecretClaims` | Transactions, deterministic stock, authored content, vendor UI/navigation, save coordination, newspaper reports, map reveals and secret claims. `TestVendorData` checks every sold map's manifest targets and Gold Run's ordinary visibility; `TestVendorContent` instantiates each sold map's secret cache scene to verify its resource UID, authored texture and Overworld exit navigation; `TestVendorNavigation` round-trips door → room → exit → doorway for all five Lazysprings vendor interiors; `TestDiscovery` covers the Frontier Cache Map's two-target reveal; `TestSecretClaims` covers both secret Location caches' one-shot rewards (sapphire and emerald) through the real Overworld handler. `TestVendors` also proves an equipped weapon cannot be sold/deposited and that a replacement keeps its owner armed when the returned starter is sold. |
| Quests, narrative and persistence | `TestQuests`, `TestQuestRewards`, `TestQuestsTab`, `TestQuestTriggers`, `TestTrailExpedition`, `TestBankRobberyContent`, `TestBankRobberyFlow`, `TestQuestDebugState`, `TestQuestDebugPanel`, `TestPrologueFlow`, `TestCutsceneState`, `TestSaveGame`, `TestSaveRestart`, `TestSaveSlots`, `TestLocationResume`, `TestNewGameReset` | Quest definitions/progress, reward validation/projection and atomic item/resource/legendary grants (Off-Trail refusal, capacity atomicity, legendary identity, duplicate protection), Journal projection and multi-row Next rendering, the quest fund, its authored fund objective and Trail Return, authored rewards, the Bank Robbery cutscene/Location/encounter content contract, cutscene triggers, the complete production Bank Robbery flow (arrival, plan, fork, herb trail, join, Snakeflats bank, escape, return), the debug quest-state engine/milestones/CLI plus the F10 panel and its SceneManager modal policy, the production prologue, cutscene state, save audit/migration, restart/slots/resume and New Game reset. |
| Overworld and Locations | `TestZoneCatalog`, `TestOverworldEvents`, `TestOverworldLocations`, `TestOverworldSpawns`, `TestOverworldChunkStream`, `TestOverworldMapCli`, `TestOverworldMapGeneration`, `TestOverworldMapProjection`, `TestTownExit`, `TestHouse`, `TestOutdoorObject`, `TestGeneratedLocationSession`, `TestGeneratedLocationFlow`, `TestExpeditionLocations`, `TestHerbPicking`, `TestHerbReachability`, `TestChunkReachability`, `TestExplosionEffect` | Zone data, event dispatch, the Wild West/Kipley Wilds/Cassidy Hills/Oakley Peak/Urie Prairie/Tillhill Marsh regular encounter pools, loot and newspaper packages, the Ridge Shelter and Shaded Well recover events, dynamic visual-party data/planning (including zero-chance roll skipping), live cleanup, Location placement, chunk-stream bookkeeping, map generation/projection (including the two secret Location caches and Gold Run's ordinary town entry), Lazysprings and Gold Run Overworld → Town → gate → Overworld routing, shared world-object behavior, the generated-Location session/flow contract (seeds, snapshots, ownership, readiness, crossings, camera, depletion and the explicit Overworld exit), the expedition-scoped herb Locations (descriptors, departure seeding, dynamic area lifecycle, clean-cut harvest commits and exact return), Clean Cut's bounded deterministic results/cancellation, gameplay-grid reachability and seeded herb generation, and the B4 particle explosion contract (silent start, layered emitters, one finish per replay). |
| Journal, UI, input and audio | `TestJournal`, `TestInventoryTab`, `TestCharacterTab`, `TestOverworldMapTab`, `TestUserSettings`, `TestInputMap`, `TestMusicPlayer` | Shell/tab lifecycle, focus and controller flows, item/character/map presentation, shared Settings preview/Apply/Revert behavior in the Journal tab and Main Menu overlay, settings persistence, bindings and music decisions. `TestCharacterTab` covers the 2 px margin/top-row/40–60 layout, four authored formation buttons (number/portrait, atomic commands, management-unavailable refusal), portrait inspection independence, outlined Move icons/tooltips/feedback, the 18-cell effective-value icon grid and source tooltips, Conditions/header removal, focus/scroll survival, malformed/empty states and long-content no-horizontal-scroll checks. Its reference 640×360 stress case covers five members, custom formation order, long content, an unavailable stat and a full four-Move list. `TestJournal` covers the real 640×360 shell focus handoff into formation/Stats, real Party Character refresh and formation commands, and real stat/Move nodes; `TestMoveGrantFlow` covers real Journal Move activation reaching the Shootout. |
| Animation and small presentation nodes | `TestActorAnimations`, `TestActorShadow`, `TestDamageNumber`, `TestHPIndicator` | Registry-built animations (including all five authored vendor shopkeeper strips), shadows, damage popups and world-space HP bars. |
| Content validation | `TestContentLint` | Cross-content ids, references, Zone names, Trail gates, quest data, the progression table (authored quests/rarities/bands) and every loot table's band, cutscene schemas, per-weapon base stats/Magazines/ranges and actor weapon ids (with broken-fixture teeth), Item effect-list validation, the shipped-Move production-consumer check (`Claw` animal exception) and broken-fixture rejection. Asset/data lint scans the OGG music registry and validates every `MusicData` playlist, cutscene music field/music shot and encounter/event music override; validates animation sheets/normal maps as readable images with matching dimensions, positive frame sizes and exact physical frame counts; and resolves every combat actor's `FrameData` hit frame against its registry attack animation's played-frame count. |

## In-tree tests

Tests outside `Tests/` are either discovered through `EXTRA_SCENE_TESTS`, run manually, or operate as interactive tools.

| Test | Automated | Purpose |
|---|---|---|
| `Location/Location Generation/Test/WFCSolverTest.tscn` | Yes | Solver correctness on synthetic inputs. |
| `Location/Location Generation/Test/WFCIntegrationTest.tscn` | Yes | Solver integration with real Location inputs, including a comparison of the recorded 24×48 chunk digests in `Tests/WFCChunkBaseline.json`. |
| `Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn` | Yes | End-to-end 32×64 generation, display, full-layout characterization and one border crossing, compared with `Tests/ClearwaterGroveSceneBaseline.json`. |
| `Tests/TestLegacyGeneratedLocationSize.tscn` | Yes | A recorded 24×48 session still generates and displays at its legacy dimensions after Clearwater Grove authoring moved to 32×64. |
| `Minigames/Gold Rush/Test/RobbingTest.tscn` | Yes | Simulated Robbing minigame flow, scoring and completion. |
| `Minigames/Poker/Test/PokerHandTest.tscn` | Yes | Hand ranking and comparison. |
| `Minigames/Poker/Test/PokerFlowTest.tscn` | Yes | Multi-game flow, Party-wallet seeding and money conservation. |
| `Nodes/Scene Manager/Test/SceneManagerTest.tscn` | Yes | Scene switching, transition guard, fade state and the Overworld position provider. |
| `Location/Locations/Test/VendorNavigationTest.tscn` | Yes (loaded by `TestVendorNavigation.tscn`) | Generic Dictionary-Location vendor navigation fixture. |
| `Game/Test/*.tscn` and `Location/Test/AnimationTest.tscn` | No | Manual movement, scene-warp and animation sandboxes. |
| `Legacy/Item Generation/ItemGenerationTest.tscn` | No | Legacy interactive item-roller tool; not an assertion suite. |

## Generated-Location benchmark baselines

### Phase 3 scaling baseline

Reviewed on 2026-12-17 with Godot 4.8 stable headless on the same development machine. These measurements isolate the 24×48 to 32×64 scaling change before Phase 4 route weights and clearance altered generated content. Timings are informational; the 0.100-second post-load frame-gap gate and deterministic fixtures remain the hard checks.

| Measurement | 24×48 | 32×64 |
|---|---:|---:|
| Cells per chunk | 1,152 | 2,048 |
| Production build samples | 77 | 77 |
| Average solve | 247.7 ms | 704.4 ms |
| Average post-processing | 28.7 ms | 48.1 ms |
| Average complete worker build | 276.5 ms | 752.6 ms |
| Initial display | 0.62 s | 0.84 s |
| Entry neighborhood idle | 1.52 s | 2.37 s |
| Explicitly requested full layout | 21.51 s | 58.09 s |
| Maximum post-load frame gap | 0.007 s | 0.015 s |
| Displayed entry cells | 1,568 | 2,592 |
| Displayed tree sprites | 406 | 945 |
| Entry idle generated chunks | 3 | 3 |
| First characterized arrival | `(2, 40)` | `(2, 14)` |

The 32×64 generated-location flow also passes twenty repeated held-movement border crossings, with one committed transition per crossing and no accidental second crossing. The second 32×64 characterization run produced 675.3 ms solve / 724.6 ms total build averages and a 0.018 s maximum frame gap.

### Phase 4 route and clearance baseline

Weighted routing, wall exclusion and deterministic two-cell clearance changed both generated content and post-processing cost. The final recorded 32×64 fixture after Steps 9–11 measured:

| Measurement | 32×64 |
|---|---:|
| Production build samples | 77 |
| Average solve | 773.9 ms |
| Average post-processing | 99.5 ms |
| Average complete worker build | 873.4 ms |
| Initial display | 1.00 s |
| Entry neighborhood idle | 2.73 s |
| Explicit full layout | 67.32 s |
| Maximum post-load frame gap | 0.009 s |
| Displayed entry cells | 2,592 |
| Displayed vegetation sprites | 919 |
| Displayed interactables | 5 |
| Entry idle chunks | 3 |
| First arrival | `(2, 33)` |

The flavour-retention change intentionally raises displayed vegetation from 644 to 919 by keeping ground-based small bushes and flowers. The replay run measured 792.5 ms solve, 96.5 ms post-processing, 889.1 ms total build, 68.52 s full layout and a 0.016 s frame gap. Both runs pass the unchanged 0.100 s gate. `TestHerbReachability` additionally proves flavour kinds and that the same seed reproduces the same post-processing retry depth.

## Current gaps

These are coverage gaps, not product requirements. Confirm a gap is still open before starting work on it.

1. **Overworld scene orchestration.** `TestOverworldChunkStream` covers the cache, queue, eviction and unload decisions. The background parse round trip, retry behavior and `Overworld.gd` crossing/adjacency orchestration still lack scene-level regression coverage.
2. **Remaining event behavior.** `TestOverworldEvents` covers injected-RNG cadence, the active-event lock, Zone-pool mapping, every explicit outcome kind (including loot capacity/overflow, Off-Trail refusals, canonical injury/recovery, quest actions and typed scene access), migrated production choices and malformed-outcome rejection; `TestContentLint` validates event outcome schemas/references and `TestEncounterFlow` covers production encounter dispatch. Remaining open coverage is production quest-linked event authoring and event-result presentation beyond loot overflow.
3. **Cutscene interpreter breadth.** Quest/party shots and the production prologue have focused coverage through `TestQuestTriggers`, `TestContentLint` and `TestPrologueFlow`. General waits, fade handshakes and full asset existence checks for unwired future arcs remain partial or manual; cutscene/prologue music fields, music shots and track assets are covered by `TestMusicPlayer`, `TestPrologueFlow` and `TestContentLint`.
4. **Location-generation glue and production herb flow.** WFC and one production Location are covered; Generated Location Polish Phases 0–2 are implemented and B3.5b is accepted. B3.5c-1 fixed expedition Continue and now proves a new shared herb scene both in-process and in a fresh process. B3.5c-2 fixed generated-herb reachability: shared gameplay adjacency, required-border/arrival/source validation, deterministic retries and seed-sweep coverage pass; ground-aligned collision and herb collection were manually verified. Every rendered herb-tree collider stays enabled and uses the original point-cloud hull centered on its recorded tile, replacing the old pass that disabled colliders within two tiles of all reachable ground and affected 505 of 596 trees in the expedition scene. B3.5c-3 validates complete Clean Cut results against generated source records and rejects malformed/duplicate commits without economy or depletion writes. B3.5c-4 moves the real Overworld player out of every anchor chunk and back, proving stream-out, exact once-only reconstruction, no duplicates and same-id reseed replacement. B3.5c-5 keeps the committed/refused result readable, blocks movement/Journal/transitions and closes exactly once on real confirmation without another payout. B3.5c-6 executes the real-body entrance probe and proves a 30-physics-frame return remains on the Overworld at the exact entrance with no automatic re-entry; returns stay disarmed until the player leaves. `TestGeneratedLocationSession`/`TestGeneratedLocationFlow` cover static sessions and flow; `TestHerbPicking`/`TestExpeditionLocations` cover Clean Cut domain behavior and production entry; `TestHerbReachability` and `TestChunkReachability` cover the new generation contract. See [Generated Location Polish](Iterative/Generated%20Location%20Polish.md). Generated-Location Phases 0–3 and the scheduler/test phases are implemented; weighted routes, two-cell clearance, expanded vegetation categories, data-driven presentation, exact revisit/restart reproduction, the deterministic overview projection, its reusable overlay, discovery signals, modal gameplay ownership, generated-scene instancing and seeded clipped decoration are covered. Automated 640×360 overview checks pass; physical-controller acceptance remains deferred. Ordinary herb gathering content remains pending; D1–D2 resource ownership is implemented.
5. **Shootout scene seams.** Rule-level combat and the larger outcome flow (effect death cleanup, overflow acknowledgment, Flee, natural-wipe Vamoose and return cleanup) are covered. Act-step selection, reposition bookkeeping, flavor-name uniqueness and stale hover-state guards remain candidates for focused scene tests.
6. **Small UI and node behavior.** Dialog, popup, tooltip and rich-text wrappers, item-number display and several small nodes have limited or no smoke coverage. Prefer small instantiate/setup checks over visual assertions.
7. **Progression and economy.** Quest rewards, the separate quest fund and the Trail expedition/Trail Return conversion are implemented and covered, including D1–D2 resource inputs, one-time resource conversion, zero-value rock/soil cleanup, format-9 Party-formation migration and format-8 `poker` persistence/migration. D3 adds and covers production Poker entry/return, Party-wallet settlement, positional blinds/rotation/cap/reset and per-Town card backs; D4 adds and covers shuffle/deal gating, action feedback, chip stacks, showdown acknowledgement/countdown, reveal/highlight/return animations and the Fold layout (`TestPokerPresentation`). Level/rarity projection is implemented; loot-band selection and unified minigame wealth beyond the D1–D4 boundary remain pending.
8. **Bank Robbery reachability and world affordances.** `TestBankRobberyFlow` asserts that saloon, ranch, Snakeflats, bank and confirmed Trail Return entries load `cutscene` first. Its herb section walks the real player body through every generated chunk and activates each source through proximity. `TestExpeditionLocations` executes the real-body entrance overlap probe and the 30-physics-frame return settle, proving no automatic re-entry and complete active-entrance geometry. `TestTrailStatus.tscn` covers the persistent On/Off Trail HUD, and the same expedition suite asserts `ClearwaterGroveIcon.png` on every active entrance. Also missing: real player movement/INTERACT through the other flow triggers and the icon-only ranch marker's discoverability.

## Planned generated-Location and herb-trail coverage

These suites belong to the scheduled work in [Generated Location Polish](Iterative/Generated%20Location%20Polish.md); their names here do not claim that the suites or features already exist.

| Workstream | Planned suites | Required proof |
|---|---|---|
| B3.5a — generated-Location foundation (implemented) | `TestGeneratedLocationSession`, `TestGeneratedLocationFlow`, extensions to `TestSaveGame`, `TestSaveRestart`, `TestNewGameReset` and `ClearwaterGroveSceneTest` | Deterministic session/chunk reconstruction, static-ownership refusals, persisted discovery/depletion, deferred initialization, checkpoint readiness, twenty repeated safe crossings plus real Input/`move_and_slide` crossings in all four directions through the authored border sensors, camera limits, explicit Overworld exit without re-entry, Continue into the recorded chunk and real-process restart. |
| B3.5b — production herb trail (accepted) | `TestHerbPicking`, `TestExpeditionLocations`, `TestHerbReachability`, `TestChunkReachability`, `TestOverworldMapTab`, `TestOverworldChunkStream`, `TestJournal`, `TestTrailStatus`, extensions to `TestTrailExpedition`, `TestBankRobberyContent`, `TestContentLint` and the restart suites | Existing suites cover seeded Clean Cut results/cancellation and held acknowledgement, descriptor/anchor data, dynamic-area spawn/stream-out/return, persistent source depletion, duplicate commits, Journal markers/blocking, descriptor scene resolution/new-scene Continue, validated reachable borders/arrivals/sources with real player traversal, same-id reseed replacement, executed real-body entrance checks, stable no-auto-entry returns, the persistent Trail HUD and dedicated entrance texture. |
| B3.5c — review remediation (B3.5c-1..6 fixed) | Extend `TestExpeditionLocations`, `TestTrailExpedition`, `TestBankRobberyFlow`, `TestHerbPicking`, `TestSaveRestart`/`SaveRestartVerify`, `TestHerbReachability`, `TestChunkReachability`, `TestOverworldChunkStream` and `TestJournal` | B3.5c-1 covers descriptor-path assertions, production Main Menu Continue and a fresh-process SceneManager Continue. B3.5c-2 covers the recorded departure seed, six definition/seed cases, deterministic source reconstruction, required borders/arrivals/sources and real player traversal. B3.5c-3 covers the complete valid result, atomic loot/depletion and a malformed matrix for source, session, quest, herb, seed, quality, quantity, type, extra keys and empty values. B3.5c-4 covers real player stream-out/return, unique exact reconstruction, same-id reseed geometry and Trail-end removal. B3.5c-5 covers accepted/refused held results, modal movement/Journal/transition blocking, real confirmation, one-shot dismissal and no second payout. B3.5c-6 covers every active entrance's texture/z/diamonds, real-body overlap and a stable 30-physics-frame return with disarm/re-arm behavior. |
| Clean Cut polish (implemented 2026-12-18) | `TestHerbPicking`, `TestExpeditionLocations` | Title shows the plant display name only and is centred; the opening state leaves the status and prompt empty; the green good window and inset yellow great window match the seeded centre, fill the track height, nest correctly and use their authored colours; the marker starts at the track edge with a contrasting colour. Each cut spawns exactly one floating quality label at the hit position with the bar's tint, good/perfect hits increment `burstCount()` and place a quality-tinted one-shot burst at the hit point, a poor cut plays no burst, and feedback labels free themselves. The completed bar starts fading before the result opens and is hidden once faded; the harvest counts up immediately after the last cut with one icon per unit and a settled pulse, the static close-up is hidden and the prompt stays empty until the owner answers, while a refusal cancels and hides the amount and icons. The first cut arms behind a 3-2-1 countdown (0.5 s per digit) without sweeping, player input during that pause resolves nothing, the label clears when the sweep starts, and input resolves once the sweep starts. The first marker pass uses the base duration and each later cut scales by `CUT_SPEEDUP`. The close-up and each accumulated icon use a single-frame herb texture, never the animation strip. |
| B4 — art/content pass (partially implemented) | `TestExplosionEffect`, `TestBankRobberyContent`, `TestContentLint` | Particle explosion contract (layered one-shot emitters, replay, single finish), the bank setting's `SafeExplosion` shot wiring, every staged action animation resolving to an authored registry state, and every actor sheet in the animation registry existing. Horse art is deferred. |
| B5 — end-to-end flow (accepted) | `TestBankRobberyFlow`, `TestTrailExpedition`, `TestQuests`, `TestQuestTriggers`, `TestContentLint` | The suite covers the production quest through real triggers, doors, cutscenes and Shootouts, and its herb section walks the real player body through every generated chunk, activates sources through proximity and acknowledges held results. Continue replacement, stream-out/return, result acknowledgement and executed entrance/stable-return gates are present through B3.5c-1/c4/c5/c6. |
| Debug quest-state tooling (Phases 1–4 implemented) | `TestQuestDebugState`, `TestQuestDebugPanel`, `TestContentLint` | Every catalog quest owns a validated milestone file enforced by the content lint; every milestone applies through the domains and passes `SaveGame.validatePayload`; applying resets prior state; a Bank Robbery milestone completes the prologue (the tutorial skip); invalid objective order, unknown commands/scenes/cutscenes and release-mode calls are rejected; CLI arguments parse/execute and invalid flags apply nothing. `TestQuestDebugPanel` proves the F10 modal's injectable service contract, milestone list, fork/join objective explorer, Apply/Apply & Jump, failure feedback, command ledger and SceneManager's F10/Journal/Vendor modal policy. See [Debug Quest State](Iterative/Debug%20Quest%20State.md). |
| Quest item/resource/legendary rewards (Phase B item 8 implemented) | `TestQuests`, `TestQuestRewards` | `TestQuests` rejects invalid reward kinds/ids/legendaries/quantities/duplicates/unknown keys and proves the read-only reward projection. `TestQuestRewards` uses the real Party/Quests/Locations/ItemGeneration autoloads to prove Off-Trail refusal and retry, a combined money+item+resource+legendary grant, full- and partial-capacity atomic refusals with no money/id allocation or partial inventory, duplicate completion protection, legendary identity/stats, and money-only rewards with a full inventory. |
| Phase E — generation scaling and content | `TestChunkGeometry`, `TestChunkPostProcessor`, `TestChunkReachability`, `TestGeneratedLocationSession`, `TestGeneratedLocationFlow`, `TestHerbReachability`, `TestSaveRestart`, `ClearwaterGroveSceneTest`, `TestLegacyGeneratedLocationSize`, further WFC integration/scene benchmarks | All new original and herb Locations author 32×64, with recorded 24×48 compatibility; worker-safe solve-plus-post-processing, demand scheduling, entry-neighborhood locality, cached crossing reuse, stale-result rejection, weighted ground-preferring routes with wall/water exclusion and two-cell clearance, isolated single-border route repair, deterministic reachable-herb capacity growth and retries, reviewed 24×48/32×64 timing baselines, legacy-session compatibility, exact vegetation reproduction across revisit, scene re-entry and a fresh process restart, recorded sprite identity, and real 32×64 player traversal with every blocking vegetation collider active. Overview projection, reusable overlay, discovery/arrival signals, modal ownership, generated-scene binding and seeded clipped decoration are covered separately. |
| Phase E — overview map | `TestLocationOverviewProjection`, `TestLocationOverviewDecoration`, `TestLocationOverviewMap`, `TestLocationOverviewModal`, `TestLocationInteractionDirectorSuspension`, `TestGeneratedLocationFlow`, `TestLegacyGeneratedLocationSize`, `TestHerbReachability`, `TestExpeditionLocations`, `TestInputMap` extensions | Discovery-only projection, deterministic seeded offsets with a cross-process fixture, decoupled seeded tree/grass decoration with a cross-process fixture, entry-only/partial/full 77-chunk content bounds at 640×360, scene overlay fit/zoom/pan/center/close with mouse and synthesized actions, live discovery/arrival updates, persisted discovery on resume, modal player/crossing/harvest/Journal blocking, director suspension, toggle input, acquired-control restoration, and binding in every generated scene including legacy and expedition sessions without static ownership. |

Run only the affected suites during each implementation stage. Useful focused selections once those suites exist are:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- GeneratedLocation
godot --headless --path . --script res://Tests/RunAll.gd -- Herb
godot --headless --path . --script res://Tests/RunAll.gd -- Expedition
godot --headless --path . --script res://Tests/RunAll.gd -- Chunk
godot --headless --path . --script res://Tests/RunAll.gd -- LocationOverview
godot --headless --path . "res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn"
```

The generated-Location characterization suites already exist and run as:

```sh
godot --headless --path . --script res://Tests/RunAll.gd -- WFC
```

The unfiltered `RunAll` remains the CI/merge gate rather than a required redundant run for every focused change.

## Manual and intentionally untested areas

- Shader and reveal presentation, outline effects and visual composition require a real renderer and manual review.
- Controller feel and focus traversal require physical-device acceptance; `TestInputMap` verifies binding definitions, not hardware behavior.
- The 640×360 layout is checked in several scene tests, but final readability and overlap review remains manual. Character's 640×360 reference case is additionally stress-tested headlessly with five members, a custom four-slot formation, long identity/modifier/description content, an unavailable stat and a full four-Move list; its 560×240 content minimum, no-horizontal-stat-scroll, Moves-above-Detail and focus assertions pass.
- Phase E item 7's non-controller 640×360 manual pass is recorded in [Phase E Manual Acceptance](../Phase%20E%20Manual%20Acceptance.md); physical-controller acceptance remains deferred.
- Phase E's full `RunAll` exit gate passed with exit code 0 on 2026-12-22, including the re-recorded `EncounterMetrics` baselines, green asset/content lint and clean shutdown cleanup with no shutdown/resource-leak warnings; per-suite logs are not retained here.
- Party Patches 1–5 close-out on 2026-12-22: the clean unfiltered `RunAll` passed all 111 tests with exit code 0, `TestContentLint.gd` passed, and `TestCharacterTab`'s 640×360 five-member/custom-formation/long-content/unavailable-stat/full-Move-grid stress case passed. Real-renderer visual polish and physical controller feel remain part of the manual review above.
- Interactive tools and sandboxes listed above are not part of CI.
- Balance conclusions come from seeded measurements and authored fixtures; they are not a guarantee of player-facing difficulty.

## Run status and known failures

This document does not retain cumulative pass counts or commit-specific run logs. Check CI for the current complete-suite result and [Issues](../Issues.md) for tracked failures. When a focused local run exposes a new failure, retain its command and distinguishing output in the issue rather than adding another historical snapshot here.
