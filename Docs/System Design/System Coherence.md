# System coherence and integration requirements

This document defines what the implemented systems need in order to function as one game rather than independent prototypes. It is based on the current code and the [Implementation gap register](Iterative/Implementation%20Gaps.md) as of 2026-11-16. Authoring locations are in the [Content and balance catalog](Content%20and%20Balance%20Catalog.md).

## 1. Coherence goals

A coherent first playable loop must satisfy all of these:

1. New Game creates one clean, deterministic initial state.
2. A Trail begins only through an explicit action in a Town and rerolls rolled vendor stock once at that boundary. On Trail enables attrition, non-town Location access and loot; Off Trail disables those mechanics while preserving town-to-town Overworld travel and quest progression. The current state must be legible in play through a persistent HUD indicator that reads `Locations`, not scene presence.
3. Overworld travel uses the same Zone identity for music, events, encounters, equipment and newspapers.
4. An event/Location/quest can launch a selected encounter and retain a typed return destination.
5. Combat consumes and produces authoritative Party state exactly once, then returns to the correct origin, town, or checkpoint.
6. Carried items, belts, equipment, money, Bank and rewards cannot become independent duplicated sources of ownership.
7. Quest completion updates Journal/map state and any level/rarity/Rodeo/reward progression through one command path.
8. Save/Continue and New Game restore/reset every persistent domain together, including On/Off Trail state; transient scene/visual state is excluded.
9. Content validation rejects broken or no-op references before they reach production.

## 2. Canonical ownership and identity contracts

| Concern | Single owner/source | Required consumers and rule |
|---|---|---|
| Zone geometry and ids | `res://Data/Overworld/ZoneData.gd` through `OverworldZoneCatalog.zoneForChunk()` | Music, visual spawns, event pools, encounter selection, equipment generation, vendors and newspapers call the same lookup. Only ZoneData contains chunk bands/default fallback. |
| On/Off Trail lifecycle | `Locations` owns the explicit state and `trailDepartureId`; all feature gates read that state | A Town action is the only start-of-Trail. A Town has two authored exits — the Off-Trail `TownExit` gate back to the Overworld and the `TrailDeparture` that starts a Trail — and one explicit end-of-Trail transition; never infer either from scene presence. Access, attrition and loot check the state independently, while quest commands and town-to-town movement remain available Off Trail. |
| World topology and coordinates | `WorldData`, `HelperVariables`, `OverworldCoordinates`, generated `OverworldMapData` | Streaming, Location collisions, player/map position, secret targets and spawn placement share conversions. Manifest is regenerated, never independently edited. |
| Location identity | Stable key in each Overworld chunk script's `locations` Dictionary, propagated to map manifest | Scene loading, vendor `parentLocationId`, quest `map_target_id`, secret `secret_id`, and last-town/checkpoint records use that id. Display labels are not a second key. |
| Party and item ownership | `Globals/Party.gd` plus `InventoryRules` | Party is authoritative for members, HP/attrition, money, carried stacks, equipped gear and belt reservations. Vendors, combat, quests, Poker and minigames execute commands; none keeps a second ownership ledger. |
| Item definition vs instance | `ItemCatalog`/gear data owns `definitionId`; Party allocates unique `instanceId` | Loot, stock, Bank, equipment and saves preserve complete rolled instances and ids. Combat-item `combatId` references a combat definition, never an instance. |
| Actor/class/act identity | Party `actorName` or `Data/Actors` path; exact class/Move/Rodeo `data.name` | Encounters reference actor content; class grants and loadouts reference validated Move ids. Indexed combat node names remain runtime-only and never leak into save/story ids. |
| Encounter identity and selection | Encounter resource path plus canonical Zone pool entry; loot/music reference their own stable names | Newspapers and gameplay read the same pool. `RatAmbush` is debug-only in production flows. A request carries the selected path, Zone, progression context and origin. |
| Quest identity and progress | `Quests` autoload and typed catalog resources | Cutscene shots are commands; Journal/map are projections. `Locations.currentQuest` must become a derived scene-selection value or be removed as a separate progression truth. |
| Scene transition and return | `SceneManager` active scene plus an encounter/quest return-context object | No system finds gameplay through `get_tree().current_scene`. Return context is explicit, validated, single-use and separate from global content selection. |
| Persistent state | Versioned domain snapshots coordinated by `res://Globals/SaveGame.gd` | Party, Quests, Locations, the Trail expedition, quest funds, Overworld position, Discovery, Vendors and cutscene flags define what persists. `SaveGame` is the only disk writer: one JSON payload, validate-before-commit with snapshot rollback, atomic replacement. Live actor nodes, visual parties, timers, tweens, modal state, pending encounters and pending combat animations do not persist. |
| Balance rules | Authored data for per-content values; named shared constants for truly global rules | No private copies of Zone bands, stat calculations, item prices, progression rarity, or scene-return rules. AI/encounter/difficulty overrides are data, not parallel manager implementations. |

## 3. Required end-to-end encounter lifecycle

### A. On/Off Trail lifecycle and departure

1. The player starts Off Trail and may travel between Towns, use town services and advance Quests. Off-Trail travel does not grant loot, apply attrition, or allow entry into non-town Locations.
2. A Town has two authored exits, and they are separate commands. The `TownExit` gate returns to the Overworld through `Locations.enterOverworld()` without starting or ending a Trail, so the party can travel between Towns and reach quest Locations while Off Trail. The `TrailDeparture` marker is the only way to start a Trail.
3. `TrailDeparture` sets the authoritative state On Trail before the scene transition and calls `startTrail()` once. Neither marker changes the Trail state, departure counter, vendor stock or rewards by itself, and neither may be inferred from scene presence.
4. Vendors synchronize stock to that departure id; incidental Overworld entry, town-gate exits, Vamoose, retreat, minigames and quest transitions neither start a new Trail nor reroll stock.
5. Any belt reservation for the journey is committed before departure. Failure leaves the player in town with a readable reason and does not start the Trail.
6. Define one explicit end-of-Trail transition. Do not infer it from loading the Overworld, entering a vendor room, completing a quest or returning from combat. The chosen transition restores Off-Trail restrictions without erasing quest progress or blocking town-to-town travel.

### B. Overworld and Location triggers

- Visual parties remain cosmetic and never call events or Shootouts.
- OverworldEvents resolves the current chunk's canonical Zone and merges generic plus authored Zone event pools using injected/deterministic RNG where tests require it.
- Location entrances validate the current Trail state before transition: Off Trail permits town Locations only and never gates town-to-town Overworld movement. Quest commands and quest-driven encounters may still advance Off Trail, but their rewards remain suppressed.
- Location ambushes and quest triggers use predefined encounter resources; they do not compose a second incompatible party format.
- Every result/ambush/quest trigger validates its encounter, Trail-state permissions and return destination before closing UI or changing scenes.

### C. Encounter request

**Status: implemented.** The bare global `pendingEncounter` handoff is replaced by one validated `EncounterRequest` contract (encounter path, canonical Zone, source/sourceId, origin, progression, Trail snapshot and optional seed). `SceneManager.launchShootout()` owns validation, origin capture, result-handler connection and one-shot return; `Globals/Shootout.gd` only holds the single pending request that `Shootout._ready()` consumes once.

| Field | Requirement |
|---|---|
| `encounterPath` | Existing `res://` encounter resource; no silent RatAmbush fallback for production. |
| `zoneId` | Canonical Zone used for pool validation, music and Zone-aware loot. |
| `trailState` | Authoritative On/Off Trail state and departure id captured at launch. It gates attrition and all rewards; it is not inferred from `origin.sceneKey`. |
| `origin` | `{sceneKey, location, overworldPosition, questId/checkpointId}` sufficient to reconstruct the exact origin. |
| `source` | `overworld_event`, `location_ambush`, or `quest`, plus the source/result id for diagnostics. |
| `progression` | Explicit quest/loot band or a reference to the authoritative progression provider; never a copied level/rarity value that can go stale. |
| `seed` | Optional deterministic encounter/loot seed policy for tests and save restoration. |

The launcher validates the whole request, connects the result handler before combat starts, and transitions through SceneManager. Double launch while transitioning is rejected. A load failure clears the pending request without consuming rewards, items, quest progress, or origin context.

### D. Combat commit and return

1. The Shootout builds one results payload containing outcome, Party fight state, Rodeo modifiers and generated loot. Attrition is recorded only while On Trail. Off-Trail fights still resolve and may advance Quests, but generate no money, items, resources or other loot.
2. `Party.applyFightResults()` is called exactly once. It commits the canonical fight-start/max-HP model, any On-Trail attrition, belt consumption and capacity-aware rewards, returning accepted/overflow details for the result screen. Off-Trail reward payloads are empty by contract.
3. The result screen delays `shootoutEnded` until overflow is acknowledged. The launcher consumes the signal once and disconnects before changing scenes.
4. Route by outcome:
   - **Victory:** apply encounter/quest completion commands as appropriate, suppressing every reward while Off Trail, then restore origin.
   - **Fled/non-wipe defeat:** restore origin without rerolling stock or silently granting victory rewards.
   - **Vamoose:** call the single Vamoose command, remove half of money plus a deterministic balance-selected 10–20% of carried inventory, and restore last town or active quest checkpoint. Equipped items and Bank contents are outside this carried-inventory loss.
5. A return failure keeps the results/context recoverable and logs a readable error; it must not reapply Party results or generate loot again.
6. Entering a designated resupply town applies the chosen HP/attrition recovery policy once. Ordinary vendor-room entry must not accidentally count as a new town arrival, start a Trail, or repeatedly heal/reset progression.

### E. Required loop acceptance test

Automate one real scene test for each source type: event, Location ambush and quest. Cover selected encounter identity, Zone propagation, one Party commit, victory/flee/Vamoose destinations, stock departure rules, overflow acknowledgment, double input, launch/load failure and no leaked modal/music/pause state. Run the reward/access cases both On and Off Trail: Off Trail must permit quests and town-to-town travel while rejecting non-town Locations, attrition and every reward source.

**Commit 2, 5 and 7 progress:** `TestEncounterFlow.tscn` covers the event source: deterministic pool selection, request/Zone propagation, double-launch rejection, real Overworld → Wild West Shootout → exact origin return, duplicate-result rejection and failed-load context cleanup. `TestVamooseFlow.tscn` covers the Vamoose outcome: last-Town interior return, non-town checkpoint Overworld-entrance return, one end-of-Trail/recovery pass, Off-Trail restriction restoration and no stock reroll. The Littlehill Grove `QuestEncounterTrigger` now provides the production quest source; it creates one validated `source: "quest"` request, and SceneManager's one-shot acknowledged result is the sole caller that completes the available objective after victory. The real quest request/scene return path is automated, and post-Issues Phase A adds a real Location-ambush launch/return. Reward/access On-vs-Off-Trail cases for the remaining source types remain open.

## 4. Event outcome contract

**Status: Events 1–6 are implemented; `none`/`text`, weighted `random`, `loot`, `resource_loss`, `modifier`, `trade`, `encounter`, `injury`/`recover`, `quest`, `scene` and ordered `sequence` outcomes dispatch once on held-result Continue.** `Events` and `Events/EventSession` own one transient neutral session with no saved nodes, pending outcomes or current choices; the shared popup blocks movement, Journal and dismissal, and presents the held result before effects. `Events/EventOutcomeResolver` validates/prepares explicit outcomes and the neutral Events context commits them. Weighted random outcomes select one of two or more branches at choice time; sequence branches are allowed and keep the concrete branch, result text, selected members and generated reward fixed while held. Event `loot`, `resource_loss`, `modifier` and `trade` use `Party.applyEventTransaction()` with candidate-state atomicity; event loot may instead generate its bundle once from a Shootout loot table. Capacity refusal leaves the held result retryable through Manage Inventory or closable through explicit Leave Reward without any Party mutation. Party owns journey-modifier instances and counter; `EventModifierProjector` projects them into `Shootout.getModifiedStat()` between Rodeo and per-fight effects, completed Shootouts consume one count, and trades/replacements share the atomic transaction. `EventCatalog` separates Overworld and Location namespace mappings, every authored event uses the canonical explicit-step schema directly, and no legacy adapter or result-only authoring path remains. `OverworldEvents` rolls at authored distance intervals using its local seeded RNG; player distance accumulation ignores scene-load and large repositioning jumps so returning or teleporting never counts as travel. The shared modal requires a choice, blocks movement and Journal, displays the result before Continue, and disables invalid choices rather than treating them as no-ops. Generated-Location events trigger after settled arrivals, persist format-2 chunk plans and restore Shootout origins exactly. `TestEventPopup` validates the 640×360 layouts and real keyboard/mouse focus, held results, Inventory retry and abandonment; physical-controller acceptance remains deferred QA.

Replace arbitrary result strings passed to an actor `pass` method with validated outcome descriptors. Keep the presentation text in event data, but resolve each choice to a domain command only after acknowledgement.

| Outcome kind | Required data and command |
|---|---|
| `random` | Two or more weighted branches, each with a positive integer `weight`, an optional unique `id`, optional overriding `result_text`, and a concrete `outcome`; nested `random` is rejected while a `sequence` branch is allowed. Select once at choice time and preserve the branch/reward through Continue. |
| `encounter` | Encounter path/pool selector, canonical Zone, origin and source id; use the encounter lifecycle above. |
| `resource_loss` | Authored `resources: [{definition_id, quantity}]` bundle of ItemCatalog resources; previews affordability and commits all-or-nothing through `Party.applyEventTransaction()`, refusing Off Trail with no partial consumption. |
| `modifier` | Known ModifierData id, member/party scope, positive integer `shootouts`; member scope resolves a random active Party member when `member` is omitted (or an explicit active member when authored); granted in the atomic Party transaction and projected into combat read order (Rodeo → journey → fight effects). |
| `trade` | Resource bundle plus modifier grant or authored mitigation (`replaces`) sharing one atomic transaction; insufficient resources or missing matching active modifier are disabled before choosing and refuse without partial cost or grant. |
| `loot` | Authored money/items or one Shootout loot-table path, generated once and committed all-or-nothing through `Party.applyEventTransaction()` at Continue; money accepts a non-negative integer, `{min, max}` range or array of those, and item quantities may be positive integers or inclusive `{min, max}` ranges rolled with the event RNG. Full capacity refuses the complete bundle without money, ids, signals or existing-item changes. Capacity refusal enables Manage Inventory retry and explicit Leave Reward. Reject Off Trail; vendor purchases in Town are not loot. |
| `injury` / `recover` | Member/target and amount routed through the canonical HP/attrition rule, not direct actor-field edits. Attrition mutations are rejected Off Trail; recovery follows the town/camp policy. |
| `quest` | Quest id/objective action routed through Quests; no direct state Dictionary writes. Allowed On and Off Trail, with rewards suppressed Off Trail. |
| `scene` | Typed scene/Location/checkpoint transition with a valid return policy. Off Trail permits town destinations but rejects non-town Location access. |
| `sequence` | Two to four ordered non-random children; Party-transaction children merge into one atomic transaction and remaining children execute in order with retry-safe progress. May be used as a `random` branch. |
| `text` / `none` | Deliberately flavor-only outcome, clearly marked so it is not an accidental no-op. |

Validation must reject duplicate event ids, unknown outcome kinds/references and missing choice outcomes. Exactly one outcome node executes per terminal choice; a `sequence` node executes its two-to-four ordered children once at Continue with merged atomic Party transactions and retry-safe per-child progress. Closing without a choice remains dismissal, not a hidden default reward.

## 5. Inventory, equipment, and belt coherence

**Status: belt ownership, Vamoose's carried-stack loss and reservation persistence are implemented.** Party members own `beltReservations` referencing carried stacks; fight setup resolves them to combat `combatId`s with source `instanceId`s; successful uses are recorded and committed once through `Party.applyFightResults()`, and unconsumed/stale reservations are reconciled. `Party.vamoose()` removes whole carried stacks and reconciles their reservations. `Globals/SaveGame.gd` persists Party reservations and next instance allocation; the second-process restart proof checks restored references and id uniqueness.

### One ownership model

- Carried stackables and rolled gear remain in Party inventory; equipped gear remains in Party member equipment; deposited gear remains in the shared Bank. Each instance exists in exactly one place.
- Belt entries reference carried `instanceId`s (and optionally a reserved quantity), not free-standing item-name copies. A stable combat loadout stores member id plus reserved entries.
- Class/equipment Move grants produce a preview of available Moves. Activated Moves are persistent Party loadout data, capped at four; combat validates rather than silently truncating production content.
- Buying, selling, depositing, withdrawing, equipping, reserving, consuming and dropping are Party/domain commands with stable reason codes. UI never edits arrays directly.

### Belt transaction boundaries

1. Editing a belt validates item type, ownership, stack quantity and effective belt space. Reservations do not create items.
2. Fight setup resolves each reservation to its combat `combatId` and carries the originating instance id into the fight context.
3. Successful item resolution records consumption once; misses, cancelled acts, unknown items and invalid targets consume nothing.
4. Fight results commit recorded consumption to Party stacks exactly once alongside other results. Unconsumed reservations remain owned and become available again.
5. Fleeing uses the same commit rule for items actually used. Vamoose then removes half of money and the selected 10–20% of remaining carried inventory without double-removing consumed instances; equipped items and Bank contents are not part of that carried-inventory selection.
6. Changing a belt's capacity cannot invalidate an existing reservation silently; reject the equipment/loadout command atomically.

Tests must prove no duplication across inventory ↔ belt ↔ Bank ↔ equipment, no free starter belt source, stack write-back on every outcome, and deterministic behavior after save/load.

## 6. Progression, quests, and rewards

Use one progression projection derived from authoritative main-quest completion. Do not independently increment `Party.level`, `Quests.currentMainQuestLevel`, item rarity and loot bands at different call sites.

**Status:** the projection is implemented. `Data/Progression/ProgressionTable.gd` authors the ladder (one row per main quest: level, rarity, band), `Quests` derives it from completed quests and pushes `Party.level`, and `ItemGeneration.rollRarity()`, the Journal level and the encounter request band all read that one value. `importState()` recomputes the projection rather than trusting the payload. The roster/combat definitions are likewise one source (`Data/Actors` via `Globals/ActorDefinitions.gd`). Rodeo/story unlocks and Stagecoach speed stay open: no Stagecoach system and no authored story Rodeo swap exists yet, so the projection has no consumer for them; item/resource/legendary quest rewards remain Phase B item 8.

| Output | Required behavior |
|---|---|
| Party level | Derived or updated once at main-quest completion and consumed by Rodeo scaling and Journal. |
| Item rarity | `ItemGeneration.rollRarity()` reads the current progression projection; vendor stock rolls at departure and retains the rolled result thereafter. |
| Loot band | Encounter/pool selection chooses an eligible band and passes it with the encounter request; loot tables validate that band. |
| Rodeo/story unlocks | Quest completion commands swap authored Rodeo ids through Party and refresh Journal/future fight setup. |
| Stagecoach speed | Read the same Party level projection; no separate speed progression counter. |
| Quest rewards | Typed, idempotent reward commands for money/items/legendaries/unlocks. Encounter `loot: false` routes payout here instead of paying nothing. Quest objectives can complete Off Trail, but those completions produce no money, items, resources or other loot while Off Trail. |
| Map and Journal | The same Quests state produces current objective/history/markers. Map target ids resolve through the generated manifest. |

Reward application first checks Trail eligibility, then inventory capacity. Off Trail produces no reward payload. On Trail, use the existing accepted/overflow result and acknowledgment, a quest reward cache, or another designed recovery path for a full inventory. Never silently delete a unique/legendary reward. Replaying a cutscene or restoring a scene must not grant a completed objective's reward twice. Implemented (Phase B item 8): `Quests.completeObjective()` checks Trail eligibility first and then `Party.grantRewards()` capacity-checks every item and commits items plus money atomically; a full inventory refuses completion so the objective stays available for retry with no partial payout or lost legendary.

The prologue continuation contract is implemented: the tutorial quest runs only inside the five premade Pistoleros Regroup Locations and keeps no quest map markers; the four main-party members are recruited into `Globals/Party.gd` as the chain finds them (their membership is part of the Party snapshot); the Finch Pond cutscene and Littlehill Grove Overworld exit are authored; the final cutscene completes the quest with no post-prologue travel quest; and the last Location exits onto the Overworld in chunk #8#18 through the shared entry anchor. Cutscene triggers are story-gated (live only while their quest completion applies) and tutorial exits carry `requiresCutscene`, so no beat can be consumed out of order or skipped. `Locations.currentQuest` stays a cutscene/setting selector, never quest state, and quest rewards remain deferred.

The narrative/session contract in [Narrative and Session Coherence](Narrative%20and%20Session%20Coherence.md) is implemented: a cutscene is one narrative transaction; silent story gates read committed progress; Save format 4 carries a typed safe Location/Overworld resume; contradictory narrative payloads are rejected before domain imports; production narrative/scene lint covers all cutscene schemas and the prologue chain; and `TestPrologueFlow` proves the real scene flow plus a fresh-process mid-prologue resume.

## 7. Stats, effects, and combat-content coherence

**Status: items 3–9, multi-target resolution, the supported-stat registry, effect/taunt modifiers and the honest per-affix support contract are implemented.** The registry (`Globals/CombatStatRegistry.gd`) drives content lint, flat effect stat modifiers, `CharacterStatCalculator`'s equipment aggregation, vendor pricing, and the shared combat/UI stat read. Additional authored effect-bearing content and representative balance/content variation remain open.

1. ✅ Define a supported-stat registry shared by content lint, `CharacterStatCalculator`, and combat reads. A stat may be `fully_supported`, `display_only`, or `unsupported`; unsupported stats must not roll as if functional.
2. ✅ Implement effect-driven stat modifiers and route every combat/UI/initiative read through `Shootout.getModifiedStat()`, including taunt's defensive buffs. Equipment-affix mechanics and equipment-granted Moves are implemented.
3. Propagate encounter Zone into loot generation. Zone-tied equipment not dropping from Shootouts is not intentional: use `dropsAnywhere` and the selected Zone exactly as vendor generation does, subject to On-Trail loot eligibility.
4. ✅ Implement multi-target resolution as a target-set pipeline shared by player and AI. Per-position taunt, effects, damage, death checks, animations and focus all see the same targets.
5. Remove basic weapon attacks for both teams. Every offensive action is an authored Move; enemy AI must gather and score those Moves through the same legality rules as the player. Make encounter kind select authored AI behavior/difficulty and enemy stats.
6. Make `hp_below` win conditions per-actor, including boss thresholds, rather than side-total HP. Boss scripts and unique Rodeos remain data-driven content.
7. Apply the canonical `Death Injury and Retreat.md` model: fighters start each Shootout at max HP with no persistent knockout debuffs. MxHP attrition is enabled only On Trail and does not leak into Off-Trail fights or travel.
8. Combine bleed stack counts so two stacks equal one damage, and make healing remove stacks. Replace the current highest-stack-only tick and encode stack conversion/healing in tests.
9. Give Jammed an explicit authored buff/debuff source and payload, and enforce no-on-hit-effects-on-Miss for attack abilities as well as any weapon Move.
10. Balance against reproducible metrics: 5–10 Round typical fights, 3–5 hits for regular enemies, 10+ for powerful enemies, and scarce meaningful healing. Record seed, Party, gear, encounter and outcome so changes are comparable. Vamoose uses half of money plus a balance-selected 10–20% of remaining carried inventory, excluding equipped items and Bank contents.

## 8. Save, Continue, and New Game contract

### Snapshot coverage

The save service must define versioned export/import/reset behavior for:

- Party members, level/progression inputs, HP/attrition state, money, inventory, equipment, belt reservations and next instance number.
- Quest runtime state, played cutscenes, current quest/Location selection, last town and quest checkpoints.
- Exact Overworld live/last-known player position, authoritative On/Off Trail state and trail departure id.
- A typed safe resume context for the active premade Location, its player position and scene selector; the Overworld default remains the fallback.
- Discovery reveals, vendor stock/Bank/departure synchronization and deterministic base seed.
- Poker/minigame persistent results after their ownership is unified.
- User settings once implemented, in a separate profile/settings payload if they should survive New Game.

**Location-resume contract:** Locations snapshot v2 records a validated `resume` value containing the scene key and the premade Location/selector/exact position. SceneManager checkpoints only after safe Location/Overworld entries (never during a shot, fade, interaction, Shootout, menu or vendor room), and suppresses the initial New Game Location entry. `continueGame()` resumes that recorded scene; Save format 4 migrates older saves to the Overworld default. Contradictory played/quest/member payloads are rejected by the narrative audit before mutation. `TestPrologueFlow` proves the full production prologue and the fresh-process mid-prologue resume.

Do not serialize active Shootout nodes, pending global encounter paths, transient visual parties, interaction targets, current modal, pause/music stack, async loaders, timers or animation state. Saving during combat/transition must either be disallowed explicitly or use a designed checkpoint payload.

### Restore and reset algorithm

1. Load and schema-check the complete file, including format version and content versions.
2. Build candidate snapshots for every domain and validate all cross-references before mutating live state. Party item ids, quest targets, vendor stock, secret ids and Zone ids must resolve together.
3. Commit in dependency order: content/progression inputs, Party, Quests/Locations, Discovery, Vendors, position, then derived UI/music state. Reuse the validate-before-commit coordinator contract already audited for Vendors/Discovery.
4. Recompute derived state rather than trusting duplicated cached values: equipment stats, current objective markers, current Zone, stock departure alignment and Journal projections.
5. On any failure, preserve the previous valid session and report the error; never partially import money/items/quests.
6. New Game calls every domain reset, closes modals, clears encounter/return context, restores the initial seed/Party/quest/position and initial Off-Trail state, and only then enters the initial scene. **Commit 5 note:** `SceneManager.startNewGame()` + `Globals/NewGameCoordinator.gd` implement this reset path and `MainMenu` uses it.

### Implemented save service

`Globals/SaveGame.gd` is the only disk writer (autoload `SaveGame`):

- **Payload:** one JSON object with `formatVersion` (currently 8), `savedAt` and exactly the `party`, `poker`, `quests`, `locations`, `generated_locations`, `expedition`, `fund`, `cutscene`, `vendors`, `discovery` and `overworld` domain snapshots. A strict key audit rejects any other key, so transient scene/combat state cannot be written, and every value must be plain JSON data (no engine types, no non-String keys, no non-finite numbers).
- **Audit before commit:** carried/equipped/reserved/Bank instance ids must be unique and resolve together, a reservation may not exceed its stack, the vendor cycle must equal the Trail departure, rolled stock must belong to that cycle, the member set must match the live Party, progression inputs must use an authored rarity, an active Trail expedition must be On Trail with consistent generated ids and pending loot, quest funds must be non-negative, and the recorded position must be numeric. `Party`, `Quests`, `Locations`, `TrailExpedition`, `QuestFund`, `Cutscene`, `Vendors`, `Discovery` and `Overworld` own their own importers and their own `formatVersion`.
- **Commit and rollback:** commit order is `party → quests → locations → cutscene → vendors → discovery → overworld`. Every domain snapshot is captured first; if an importer rejects its payload (content drift included), the domains already committed are restored from those snapshots, so a failed load preserves the previous valid session. `validatePayload()` is pure and runs before any mutation.
- **File handling:** the temp file is written, read back and compared byte-for-byte before the previous file is renamed to a one-generation backup and replaced; a leftover backup is recovered when the main file is missing. JSON cannot express the int/float distinction, so integral numbers are normalized back to ints on read.
- **Migration:** version 1 is the pre-service payload pinned by `Tests/TestVendorPersistence.gd` (Party money/inventory, vendor and discovery states, one scalar departure id). `migrateLegacyVendorAudit()` fills the missing domains from the canonical New Game snapshots, raises the instance-id counter past every carried id and drops reservations whose stack is gone. Removed content ids are never re-mapped: the domain importer rejects them and the previous session survives.
- **Checkpoints and Continue:** `SceneManager.autosaveEnabled` records a checkpoint when the session leaves the Overworld, enters a safe Location/Overworld boundary, and when New Game starts without an existing valid save. The Main Menu enables **Continue** only while a valid save exists, and `SceneManager.continueGame()` restores the recorded scene (Overworld or Location), clears transient contexts and resumes it.

Enable Continue only after a valid save exists and an application-restart test passes. `Tests/TestSaveRestart.tscn` is that proof: it plays a session, saves, spawns a second Godot process that restores and verifies every domain (including the exact position, departure/stock synchronization, reservation references and id uniqueness), then exercises the production Continue route. Migration is covered by `Tests/TestSaveGame.gd`; save-slot management and user settings are implemented and covered by `Tests/TestSaveSlots.tscn` and `Tests/TestUserSettings.tscn` (Phase E item 2 added the shared Apply/Revert policy and Main Menu entry).

## 9. Remaining cross-system requirements

### Dynamic visual parties

`Data/Overworld/SpawnData.gd`, the pure seeded `Overworld/OverworldSpawnDirector.gd`, the visual-only `OverworldActor`, `Actors/VisualSpawns` and `Timers/VisualSpawnTimer` are implemented (Phase D item 6). Parties use canonical Zone lookup, shared coordinates, atomic party roots, off-screen/player margins, caps, lifetimes and chunk cleanup, and never generate encounters, rewards, saves or event triggers. Only content/balance tuning, extra party definitions and moving-party navigation remain open.

### Vendors, newspapers, and secrets

- Newspaper prose and enemy composition continue to use the same Zone pool as gameplay. If an encounter is not eligible in that Zone, it cannot appear in that Zone's report.
- Fixed offers must resolve working mechanics. Add boosts/explosives/magazines/camp items only with their actual consumers. Vendor purchases in Town are allowed Off Trail because they are purchases, not loot.
- A revealed secret is not complete until its world destination, reachable navigation and reward interaction exist. Reward claims need persistent one-shot state if they are unique, must be rejected Off Trail, and must not bypass the non-town Location gate.
- Keep stock reset tied to explicit Trail start, and vendor-room return separate from town recovery and Trail state transitions.

### Poker and other minigames

Poker now uses Party money directly through the Off-Trail signed `Party.transferMoney()` settlement, has SceneManager entry/return context from the Lazysprings saloon table, a progression-scaled hand cap and settled table-state persistence; `PokerMoney` is removed. Bear Hunt/Gold Rush points/materials convert to Party resources through explicit capacity-aware result commands, and Trail Return is the only resource-to-money boundary. Any conversion or reward payout is disabled Off Trail.

### Music, Settings, Flair, and presentation

- Settings owns audio volumes and game options; MusicPlayer consumes them without changing playlist decision data. The Settings tab currently adds only the confirmed quit-to-menu route; audio and disk-save controls remain unavailable.
- Every `MusicPlayer.on_scene_changed()` call invalidates the prior Overworld Zone. The Overworld must then re-request its chunk Zone, so returning to the same Zone starts Zone music rather than continuing a Location track or Shootout stinger.
- Gameplay input actions carry keyboard and standard gamepad events together. Movement uses left stick plus D-pad, `INTERACT` uses A, and `TOGGLE_JOURNAL` uses Start; real-device 640×360 feel still requires manual acceptance.
- Flair is implemented in SceneManager's pre-swap transition with one shared encounter-loading/selection path, so text and combat cannot disagree; the duplicate in-combat start banner is removed.
- Finish 640×360 keyboard/controller/visual reviews for Journal, vendors, Shootout, maps and new content. Automated layout assertions do not replace this gate.

### Scene and service access

Use dependency injection or `Globals/SceneReferences.gd` for gameplay-scene access. It resolves through `SceneManager.get_current_scene()`, unwraps the authored Location beneath the generic loader, and falls back to the tree's current scene only for direct F6/focused-scene runs. Events, visual spawns, Location actors and minigames no longer call `get_tree().current_scene` in production. Autoloads own cross-scene domain state; scene nodes own only live presentation/interaction state.

## 10. Content-validation gate

Add a single production content-lint entry point, run before the full suite and in CI, covering:

1. **Schemas and uniqueness:** every data Dictionary/Resource has required fields; duplicate `data.name`, definition ids, encounter ids, vendor ids, quest ids and event ids fail.
2. **References:** actor/class/Move/Rodeo/effect/item/loot/encounter/pool/quest/map/vendor/Zone references resolve exactly.
3. **Assets:** actor Overworld/Shootout animations, Move/item animations, sprites, backgrounds, OGGs, noise resources and FrameData hit frames exist.
4. **Rules:** positions, team caps, Magazine lengths, win conditions, weights, stack limits, prices, sale ratio, AI selectors and progression bands are valid.
5. **Functional support:** consumable combat ids, map effects, event outcomes, item stats/Move grants and quest rewards resolve implemented mechanics; unsupported content fails rather than shipping no-ops.
6. **Trail rules:** every Location entry and reward source declares/uses the shared Trail-state gate; Off-Trail quests and town travel remain available while non-town access, attrition and loot are rejected.
7. **World reachability:** generated manifest targets, secret destinations, vendor interiors/doors and quest transitions exist. Regenerate map outputs and require `--check` to pass. Commit 24 extends this to cutscene setting/`nextLocation` references, quest-shot objective order, party roster ids, encounter-trigger references and Location exit/`requiresCutscene` chains.
8. **Persistence:** all persistent content state, including On/Off Trail state, round-trips with stable ids and no duplication; transient content is absent.

Production should fail closed for malformed content. Warn-and-skip remains useful for isolated tooling/tests, but it must not turn a broken live encounter or paid item into silent empty behavior.

**Commit 6 status:** `Tests/TestContentLint.gd` implements the uniqueness rule (1), reference resolution for Moves/items/effects/classes/actors/loot/encounters/backgrounds and canonical Zone ids (2, 5 partially), the `hp_below` rule shape (4 partially) and the Trail gates for reward producers and non-town Location entrances (6), with a fixture test proving it rejects broken content; `Tests/TestEncounters.gd`/`TestLoot.gd` cover duplicate encounter/loot/Move names and `hp_below` side-total fields, and `Tests/TestOverworldEvents.tscn` covers event outcomes. Commit 24 closes the narrative/scene part of (7): all 93 cutscene schemas/gameplay references, the playable prologue's setting/`nextLocation`/exit/`requiresCutscene` chain, the quest encounter and quest map targets are linted, and `TestPrologueFlow` drives the real SceneManager prologue through the acknowledged Shootout and fresh-process resume. Full asset lint for unwired future arcs and general world reachability remain open.

## 11. Dependency-ordered implementation plan

The concrete first delivery slice for phases 0–2 (authoritative Trail state, the encounter request/router, shared belt ownership, the decided combat rules, Vamoose/New Game, and the content lint and documentation closure) was delivered by the first-steps slice (commits 1–13).

**Current delivery status:** The production quest-encounter launch/result route, return-to-menu flow, standard controller bindings and Overworld Zone invalidation are implemented. Multi-target acts share one target-set pipeline; effect/stat reads use the supported-stat registry; the versioned save service provides validated restore, Overworld checkpoints and the second-process restart proof. Class/equipment Move grants, supported-affix contracts and differentiated encounter AI are live, with reproducible metrics whose Phase C item 4 authored balance pass now lands the committed fixtures at 6 rounds with party victory (the earlier ~1-round WildWestRaiders deviation is closed). Physical-controller and visual acceptance still require manual review; automated tests establish production paths but not feel.

The phase table below remains the capability boundary for future work. Historical delivery sequences and exit-gate detail are not tracked in this status paragraph.

| Phase | Work | Exit gate |
|---|---|---|
| **0 — Apply decided rules and lint foundation** | Encode the canonical HP/knockout, bleed, no-basic-attack, per-actor boss-HP, Vamoose-scope and Zone-loot decisions; define the supported-stat registry and canonical ids; add duplicate/reference/asset lint. Stop generating unsupported paid affixes or mark them unavailable honestly. Keep Poker house rules explicitly open. | Decided rules have one implementation contract and tests; production content lint fails on deliberate broken fixtures and passes valid current content. |
| **1 — Complete the playable encounter and Trail loop** | Implement authoritative On/Off Trail state and its start/end transitions, access/attrition/loot gates, encounter request/origin router, event outcome execution, Zone-aware pool selection, production launch/return, Vamoose/checkpoint handling, town recovery and scene-access migration. Add one Wild West end-to-end path. | Event and direct Location/quest fights launch, apply Party results once, and return correctly for victory/flee/Vamoose. Off Trail permits quests and town-to-town travel but blocks non-town Locations, attrition and every reward source; no debug fallback or soft lock. |
| **2 — Unify inventory and progression** | Implement shared belt reservations/write-back, class/equipment Move grants, Trail-aware quest reward execution, one level/rarity/band projection, Zone-aware loot and full New Game/save coordinator, including On/Off Trail state. | Purchased consumables work in combat without duplication; quests progress in either state while rewards pay only On Trail; application-restart restore is exact and atomic. |
| **3 — Finish required combat mechanics** | Implement multi-target acts, supported affixes/equipment abilities, differentiated Move-only AI, per-actor boss conditions, and the decided max-HP/no-knockout, combined-bleed and Vamoose rules. Add full Party/enemy content needed for representative fights. | Reproducible combat tests and scene tests pass for every shipped mechanic and both Trail states; no basic attacks or displayed inert stats remain; target balance metrics can be measured. |
| **4 — Expand coherent content** | Add other Zone actors/pools/loot/newspapers, bosses, quest arcs/map targets, prologue continuation, legendary awards, secret destinations/rewards, additional towns/vendors and general-store mechanics. | Every new entry is reachable, functional, lint-clean, persistent and represented in an end-to-end test or authored acceptance case. |
| **5 — Ambient systems and acceptance** | Implement dynamic visual parties, Flair, Poker/economy integration, Settings, remaining WFC/Location content improvements, bespoke art and all manual UI/controller/visual passes. | Full automated suite and content lint pass; generated map is current; real 640×360 gameplay loops and ambient cleanup pass manual acceptance. |

Phases 0–2 should not be bypassed by adding more Zones or items. More content increases the cost of fixing identity, ownership and return-flow mistakes.

## 12. Definition of a coherent completed feature

A feature is complete only when all applicable statements are true:

- Its content has a stable id and one authoritative dataset.
- Its runtime entry point is reachable through SceneManager or a domain trigger, not only a test scene.
- It consumes the canonical Zone/Party/Quest/Location providers rather than copying their state.
- Its Location access, attrition and rewards obey the authoritative On/Off Trail state, while Off-Trail quests and town-to-town travel continue to work.
- Its effects execute once and survive every cancellation, failure, scene exit and repeated-input path without duplication.
- Its UI presents actual mechanics and handles empty/error/full states at 640×360 with mouse and keyboard/controller.
- Its persistent state participates in New Game and validate-before-commit save restore; transient state is cleaned up.
- Its references and assets pass content lint, focused and full tests pass, generated resources are current, and required manual acceptance is recorded.
- Its source design doc, this coherence plan, and the gap register are updated to reflect the shipped behavior rather than historical plans.
