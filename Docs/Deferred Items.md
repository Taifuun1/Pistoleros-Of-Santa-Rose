# Deferred Items

**Status: living register, compiled 2026-12-20 from every document under `Docs/`.** This is the one index of work the project's docs mark as deferred, out of scope for the current iteration, optional, or postponed to a later pass. It adds no new commitments and supersedes no source: each row names the doc that owns the decision and the detail stays there. Work that is *scheduled* rather than deferred lives in [Post-Issues next steps](System%20Design/Iterative/Next%20Steps%20Implementation%20Plan.md#post-issues-next-steps-current-plan); unbuilt gaps live in the [Implementation gap register](System%20Design/Iterative/Implementation%20Gaps.md); open bugs live in [Issues](Issues.md).

**Labels**

- **Deferred (owner):** explicitly outside the current iteration by owner decision.
- **Deferred (scope):** an explicit out-of-scope boundary in a design doc or phase.
- **Later content:** the machinery exists or is planned; the content is authored later.
- **Deferred QA:** an acceptance, lint or test step postponed on purpose.
- **Optional polish:** a nice-to-have that is not blocking.

Where a source doc's wording has gone stale, the row says so and points to [Resolved deferred items](#6-resolved-deferred-items-not-open).

## 1. Explicitly deferred scope (owner decisions)

Merged from the [Next Steps Implementation Plan](System%20Design/Iterative/Next%20Steps%20Implementation%20Plan.md) ("Explicitly deferred", "Deferred unchanged" and the phase notes) and the [Implementation gap register](System%20Design/Iterative/Implementation%20Gaps.md) §7. These are outside the current iteration and "do not justify bypassing Phase A–D prerequisites".

| Item | Source | Notes |
|---|---|---|
| Controller/navigation polish and the physical-controller acceptance pass | Next Steps; Gaps §6–§7; [Generated Location Polish](System%20Design/Iterative/Generated%20Location%20Polish.md); [Testing](System%20Design/Testing.md) | Automated 640×360 mouse/keyboard checks pass and the non-controller Phase E item 7 pass is recorded in [Phase E Manual Acceptance](Phase%20E%20Manual%20Acceptance.md); the physical gamepad/640×360 pass is deliberately last and must not block P0/P1. |
| Vendor schedules, haggling, buyback and per-town Banks | Next Steps; Gaps §7; [Location Vendors](System%20Design/Location%20Vendors.md) | One shared Bank stash exists; scheduling/haggling/buyback are new design. |
| Fog of war and fast travel | Next Steps; Gaps §7; [Overworld Map](System%20Design/Journal/Overworld%20Map.md) | Explicit out-of-scope for the Journal map. |
| Moving visual parties | Next Steps; Gaps §7; Overworld Spawns | Parties stay stationary; no Overworld navigation/streaming design. |
| Mid-fight reinforcements | Gaps §7 | Outside the current iteration. |
| Direct unequip / drag-and-drop | Next Steps; Gaps §4, §7; [Inventory and Equipment](System%20Design/Journal/Inventory%20and%20Equipment.md) | Replacement-only swaps remain the rule; unequip needs an inventory slot plus a no-weapon combat rule. |
| Player-selected loot | Next Steps; Gaps §4, §7; [Rewards](System%20Design/Shootout/Rewards.md) | Loot deterministically takes what fits and requires overflow acknowledgment. |
| Exact level-scaled Rodeo text in the Character tab | Next Steps; Gaps §4, §7; [Character](System%20Design/Journal/Character.md); [Journal](System%20Design/Journal/Journal.md) | Waits for a shared pure Rodeo scaling/display projection (do not duplicate `ShootoutRodeoManager.applyLevelScaling()` in UI). |
| Cross-tab shortcuts / Journal selected-member navigation | Next Steps; Gaps §4, §7; Character | Must not let tabs find each other through node paths. |
| Loading-screen/ambient polish (loading progress art, configurable transition presentation) | Next Steps; Gaps §4, §7; [Scene Manager](System%20Design/Scene%20Manager.md) | Core registry/fades/threaded loading exist; progress presentation is polish. |
| WFC solver reflections/backtracking/border seeding/debug visualisation | Gaps §4, §7; Generated Location Polish | Separate optional solver work. |
| Bespoke vendor art for further towns | Gaps §3; Location Vendors; Next Steps Phase D item 6 | All five Lazysprings vendors now have authored shopkeeper idles; other towns have no authored vendors. |
| Further combat balance tuning beyond the Phase C pass | Next Steps Phase C item 4 (pass implemented 2026-12-21); Gaps §6; [Enemy AI](System%20Design/Shootout/Enemy%20AI.md) | The recorded WildWestRaiders deviation was closed by the Phase C authored balance pass (enemy HP raised). Stats Phase 6 (2026-12-29) re-recorded the approved D-16 baselines after shifting non-Lasso actor/generated weapon base damage +5, capping actor Style/Sand at 2 (and high class Sand at 2), and making AI scoring use non-consuming Hit-quality previews so a Miss Chamber cannot deadlock it. All eight current `EncounterMetrics` fixtures replay exactly with party victory: Wild West Raiders 5 turns/1 round, KipleyWildsWaylay 19/4, CassidyHillsStandoff 12/3, OakleyPeakStandoff 8/2, UriePrairieStandoff 10/2, TillhillMarshStandoff 14/3, Wyatt boss 6/1, KipleyWildsStandoff 9/2. Further tuning of placeholder class/weapon/enemy numbers stays owner-deferred. |
| Horse art (B4) | Next Steps Phase B item 5; [Bank Robbery Implementation Plan](System%20Design/Iterative/Bank%20Robbery%20Implementation%20Plan.md); [Quests](Quests.md); Testing | The B4 explosion/staging pass shipped; horse art is the remaining B4 art scope and does not block the quest flow. |
| Brewery prop art | Bank Robbery Implementation Plan | Not required. |
| Cutscene setting floors as blockout art | Bank Robbery Implementation Plan | Intentionally blockout until a later visual pass. |
| Stagecoach speed and story Rodeo unlocks | Next Steps Phase B item 9; Gaps §2 | No Stagecoach system exists and no story Rodeo swap is authored; inventing either would add content without a consumer. |
| Gamepad-layout persistence/remapping | Next Steps (commit 15, Phase E); Gaps §3 | Standard bindings are project-level; remapping system does not exist. |
| Mid-cutscene and mid-combat saving | Gaps §1; [Narrative and Session Coherence](System%20Design/Narrative%20and%20Session%20Coherence.md) | Deliberately never saved. |
| Excluded affix backlog (`mxEn`, lasso damage, loot gems, affliction duration, turn order, etc.) | [Weapons and affixes](Weapons%20and%20affixes.md); Next Steps "Deferred unchanged"; Gaps §2 | Turn order duplicates the initiative contract; the rest need systems that do not exist yet. Legacy items keep their text, pricing and validity. |

## 2. Deferred gameplay and content by domain

These rows are deferred or out of scope for a specific doc/phase, or are content waiting on authored data. Some are inside a planned phase (see the Next Steps plan); they are still not shipped work.

### 2.1 Economy, rewards, loot, items

| Item | Source | Notes |
|---|---|---|
| Production legendary quest awards | Gaps §2 | The objective reward pipeline now supports unique `legendary` rewards atomically (Phase B item 8); no production quest authors one yet. Do not add legendaries to ordinary Shootout loot. |
| Authored mid/late loot tables and pool-side band selection | Gaps §2; Testing #7 | The progression band is authoritative; tables and pool-side selection are later content work. |
| Loot coverage and balance values | Gaps §3 | Other enemy parties, progression bands and Zone-specific rewards still need authoring; existing table values are placeholders. |
| Author content that uses newly supported affixes deliberately | Gaps §2 | Balance-pass work after commit 12's affix support. |
| General-store offers whose mechanics do not exist | Gaps §2, §3 | Explosives, magazines, cigar packs, one-time boosts and camp recovery items are deliberately not sold. Doctor's Kit and Frontier Cache Map have working mechanics and production offers; recovery events use the existing `Party.reduceInjury()` seam. |
| Camp/rest and camp-item producers beyond the town boundary | Gaps §1 | `Party.reduceInjury()` is used by the recover events (`Ridge Shelter`, `Shaded Well` and earlier camp/food events); full supplies, manual camping and camp-item producers remain unbuilt. |
| More secret maps/targets and reward variety | Gaps §3; Location Vendors | Two secret Location caches are authored (Snowline Cache, Causeway Cache); Gold Run is an ordinary town. No production `secret_item` target exists yet, and more maps/rewards remain content work. |
| Supplies system | [Features](Features.md) | Party and Shootout supplies, three bars, semi-random automatic use, manual camping and camp meals are unbuilt. |
| Party member selection (four of five active in Shootouts) | Features | Listed under "Open features"; Moves selection already exists in the Character tab. |
| Richer retreat presentation (Vamoose) | Gaps §1 | Routing and the loss rule are complete; presentation polish is deferred. |
| Exact vendor stock counts/prices/sale ratio/affix valuation | Gaps §3; Location Vendors | First-pass balance values, not final. |

### 2.2 Combat and loadouts

| Item | Source | Notes |
|---|---|---|
| More bosses; production use of `defeat_actor` / `survive_rounds` | Gaps §2; [Encounters](System%20Design/Shootout/Encounters.md) | Wyatt Garrett is the first boss; the other win-condition types are implemented and linted but unused by production content. Balance values stay placeholders. |
| Story-specific Rodeo swaps (Walker and other characters) | Gaps §2; [Combat](Combat.md) Q10; [Rodeos](System%20Design/Rodeos.md) | Quest completion never swaps `Party.party[...]["rodeo"]` yet, and `Natural Gunslinger` and other Rodeo files have no acquisition path. |
| Class/level stat growth | [Rewards](System%20Design/Shootout/Rewards.md) | Stat derivation reads level-scaled bases when the quest-side system lands (out of scope there). |
| Armor calculations and whether piercing/decrease stack with themselves | [Damage and Stats](System%20Design/Shootout/Damage%20and%20Stats.md) Q4; Combat Q12 | Explicitly deferred until armor calculations exist; the step-5 hooks are the seam. |
| Broader Jammed payload redesign | [Cylinders](System%20Design/Shootout/Cylinders.md) Q3; Gaps §2 | The class-owned `jammed` payload works; redesign is deferred. |
| Taunt-buff content and world-space effect icons (final art) | [Effects](System%20Design/Shootout/Effects.md); [Shootout UI](System%20Design/Shootout/Shootout%20UI.md); Gaps §2 | The taunt payload and effect-icon summary exist; authored content and world-space rows remain. |
| Unify registry hit frames with `FrameData` | [Actor Animations](System%20Design/Actor%20Animations.md) | `FrameData` remains the single combat hit-frame read until a deliberate unified contract is designed. |
| Broader encounter content for multi-target effects | Gaps §2 | The shared target-set pipeline exists; more authored multi-target effects are content work. |
| More enemy variety and better-profiled class/role actors | Gaps §2 | Actor roster covers the current encounters; more variety and balance passes stay later. |

### 2.3 Zones, encounters, events, newspapers

| Item | Source | Notes |
|---|---|---|
| Vendor catalogs outside the Wild West towns | Gaps §3 | Catalogs stay authored for the Wild West towns only and fail closed elsewhere. |
| Production quest-linked event choices | Gaps §1; Testing #2 | The `quest` event outcome kind is implemented and tested; production event content does not yet author a quest-linked choice. |
| Authored Location-ambush callers | Gaps §1 | The launch/return round trip is proven from a pregenerated Location; production ambush caller content remains later integration work. |
| Missing Overworld chunk scenes inside the declared grid | [Content and Balance Catalog](System%20Design/Content%20and%20Balance%20Catalog.md) | Missing chunk scenes are coverage holes, not automatic grid changes. |

### 2.4 Overworld, spawning and ambient NPCs

| Item | Source | Notes |
|---|---|---|
| Overworld Spawns content/balance work | Overworld Spawns | Initial rates, lifetimes, population caps and off-screen/player-distance margins; terrain classification and which party definitions use each tag; people and additional animal animation assets and party compositions; formation art/polish and whether ambient wandering needs a separate streaming navigation design. Do not add human-party content before its animation assets exist. Current spawn data is a first pass. |
| Overworld Locations/Towns proximity icon | [Features](Features.md) | No proximity icon fades in above Location/Town tiles yet. |
| NPC flavour system | Features | Background Town NPCs, per-Town sprite pools, moving/talking with speech bubbles, entering/exiting houses (and whether individual NPCs are tracked until Trail). |
| Tutorial extensions | Features | A scripted teaching Shootout (Moves, targeting, status effects, turn order), first-time Town onboarding (shops, Trail departure, supplies, inventory) and a camping tutorial (blocked on supplies/camping). |
| Overworld wandering/streaming navigation design | Overworld Spawns | Only needed if ambient wandering is ever justified; current Location pathfinding is not an Overworld solution. |

### 2.5 Journal and UI

| Item | Source | Notes |
|---|---|---|
| Direct unequipping, drag-and-drop, manual slot rearrangement, sorting/filtering/search, cross-character comparison, equipped-item dropping | Inventory and Equipment; Gaps §4 | Explicitly out of scope for the first iteration. |
| Using consumables outside combat | Inventory and Equipment | Out of scope; `Use` exists only for supported out-of-combat effects (maps). |
| Rich belt editing (quantity pickers, stack splitting, drag-and-drop), shared-inventory assignment and consumption write-back | Inventory and Equipment; [Moves Items and Ducks](System%20Design/Shootout/Moves%20Items%20and%20Ducks.md); Gaps §4; Character | Only the one-action To Belt/From Belt exists; persistent belt arrays stay a separate unexamined item source until belt editing is designed. |
| Read-only Move/belt inspection | Gaps §4 | Explicitly deferred. |
| Rendered character model / presentation | Character follow-ups; Journal | Static icon remains the fallback; consider a model only when the text/stat layout has spare space. |
| Live Shootout Journal access decision | Character follow-ups; Journal open decisions | Decide whether Character stays the journey sheet or gets a live-combat provider; exact scenes that permit Journal access (Shootouts/minigames) remain open. |
| Controller glyphs, global vs remappable tab shortcuts, final tab order and art direction | Journal open decisions; Gaps §4 | Shell handoff is decided; glyph art and global/remappable shortcuts remain open. |
| Quest tab out-of-scope features | [Journal/Quests](System%20Design/Journal/Quests.md) §Out of scope | Accepting/abandoning/restarting/manual tracking; filters/categories/search/side-quest presentation/tracked HUD; optimal ordering hints, optional/failure/timed objectives; arbitrary branching trees or a second quest engine; narrative-only log entries; reward display/claiming and Inventory/Character links; Location/dungeon maps, routes, moving-actor targets, fast travel or on-foot tracking; save format/slot/migration UI ownership; bulk conversion of legacy cutscene data. |
| Overworld Map out-of-scope features | Overworld Map | Fog of war, fast travel, route finding, Location/dungeon maps, visual-party markers and quest-target tracking of moving parties. Also deferred: fog, Zone shading and decorative treatments, on-screen control hints/legend, optional edge/coast outlines and palette hue tuning. |
| Other towns' vendors / vendor interior breadth | Gaps §3; Location Vendors | Only Lazysprings has placed vendor interiors; the other four reuse existing art and other towns have none authored. |
| PlayerReveal coverage for other Locations | Gaps §3; [PlayerReveal](System%20Design/PlayerReveal.md) | Controller, groups and materials need explicit scene authoring/manual QA outside Clearwater Grove; not a global automatic effect. |

### 2.6 Narrative, cutscenes, persistence

| Item | Source | Notes |
|---|---|---|
| Future-arc placeholder setting scenes/assets | Gaps §3; [Narrative and Session Coherence](System%20Design/Narrative%20and%20Session%20Coherence.md) | Intentionally exempt from full asset/reachability lint until those arcs are wired; schema/reference checks still apply. |
| Additional backtracking scenes | Narrative and Session Coherence | Explicitly out of scope for commit 24. |
| Cutscene interpreter breadth (general waits, music hooks, fade handshakes, full asset existence checks) | Testing #3 | Partial or manual coverage remains. |
| Mid-cutscene/combat restore | Gaps §1; Narrative and Session Coherence | Only safe Location/Overworld boundaries checkpoint. |

### 2.7 Minigames and generated Locations

| Item | Source | Notes |
|---|---|---|
| Ordinary (non-quest) herb gathering content | Gaps §2; Testing #4 | Bank Robbery's Clean Cut stays on the expedition-owned harvest/depletion contract; ordinary gathering content remains pending. |
| Dynamic animals in generated Locations | Gaps §4; Generated Location Polish | Remains optional beyond the implemented generation/vegetation/route work. |
| Persisting an active Poker hand/deck/in-flight cards/bets | [Shared Economy plan](System%20Design/Iterative/Shared%20Economy%20and%20Poker%20Implementation%20Plan.md) §Out of scope | Only settled economy results and settled table state persist. |
| Second currency, Poker escrow or chips-to-resources conversion | Shared Economy plan; [Poker](System%20Design/Poker.md) | Explicitly out of scope: Party money is the only player money pool. |
| Unified minigame wealth beyond D1–D4 / loot-band selection | Testing #7 | Pending beyond the implemented D1–D4 boundary. |

## 3. Deferred presentation, art and optional polish

| Item | Source | Notes |
|---|---|---|
| Horse art (B4) | Bank Robbery Implementation Plan; Next Steps; Quests | Deliberately deferred; see §1. |
| Cutscene setting floors as blockout | Bank Robbery Implementation Plan | Later visual pass. |
| Brewery prop art | Bank Robbery Implementation Plan | Not required. |
| Bespoke vendor NPC/interior art | Gaps §3; Location Vendors; Next Steps Phase D item 6 | Four of five Lazysprings vendors still use the shared placeholder idle; other towns have no authored vendors. |
| `.ase`-to-registry animation authoring tool | [Actor Animations](System%20Design/Actor%20Animations.md) §Open (intentionally deferred) | Worth building when the sheet count grows. |
| World-space effect icons and final effect art | Shootout UI; Effects; Gaps §2 | Effect summary icons exist; world-space rows and final art are pending. Placeholder icons cover effect types without art. |
| Optional map art polish | Overworld Map | Edge/coast outlines on the detailed map, further palette hue tuning, terrain speckle/art polish. |
| Formation art/polish for Overworld parties | Overworld Spawns | Content/polish after dynamic parties exist. |
| Final Journal tab art direction | Journal open decisions | Non-blocking. |
| Player art | Actor Animations; Bank Robbery Implementation Plan | Not deferred: Walker Langley is the played character, so `PlayerLocation` intentionally uses his authored Idle/Run sheets; the Overworld player remains the wagon. |

## 4. Deferred QA, validation and documentation debt

| Item | Source | Notes |
|---|---|---|
| Physical-controller acceptance pass | Next Steps Phase E item 7; Gaps §6; Generated Location Polish; Testing | The non-controller 640×360 manual pass (two-minute Journal audio, Shootout presentation, cutscene fades/backtracking, map reveal, mid-prologue Continue) passed on 2026-12-22 and is recorded in [Phase E Manual Acceptance](Phase%20E%20Manual%20Acceptance.md). Physical controller navigation remains deferred by owner decision. |
| Remaining manual visual reviews | Character; Inventory and Equipment; Overworld Map; Issues; Location Vendors; Testing | Character multi-member visual/controller review; Inventory 640×360 layout review; Overworld Map in-game marker/focus sign-off; music 640×360 audio reconfirmation; Location Vendors manual acceptance pass. Headless tests never close a manual review. |
| Scene-flow QA | Next Steps Phase E item 2; Gaps §6; Testing #8 | Event choices for loot/injury/quest/scene outcomes; real player movement/INTERACT through the other flow triggers; the icon-only ranch marker's discoverability (the Issues fix now hands off via cutscene `nextEncounter`, so verify whether this is stale). Return-load failure, Location ambush, and the larger effect-death/flee/Vamoose/overflow/return-cleanup scene are covered. |
| Overworld scene orchestration coverage | Testing #1 | Background parse round trip, retry behavior and `Overworld.gd` crossing/adjacency orchestration lack scene-level regression coverage. |
| Event distance/cooldown closure coverage | Testing #2 | Needs coverage when the remaining outcome kinds are supported. |
| Shootout scene seams | Testing #5 | Act-step selection, reposition bookkeeping, flavor-name uniqueness and stale hover-state guards are candidates for focused scene tests. |
| Small UI/node smoke coverage | Testing #6 | Dialog, popup, tooltip and rich-text wrappers, item-number display and several small nodes have limited or no smoke coverage. |
| Progression/economy coverage | Testing #7 | Loot-band selection and unified minigame wealth beyond D1–D4 remain pending. |
| PlayerReveal manual visual QA | Gaps §3 | Locations outside Clearwater Grove need explicit scene setup and manual QA. |

## 5. Open design questions parked in source docs

These are unresolved decisions, not scheduled implementation tasks; most do not block anything yet.

- **Damage and Stats** Q2–Q3: whether rifle/shotgun "defense increases damage" is capped by the target's defense, and whether rounding happens once at the end or per step.
- **Combat** Q12: armor calculations and self-stacking of piercing/decrease (also in §2.2).
- **Cylinders** Q2, Q4: Special Chamber conflict priority when several Magazines share a slot (proposal: weapon > class > character), and whether cylinder effect `chambers: [indices]` are absolute or relative to the current Chamber. Also, **Combat** Q1: the Dust Whisperer's dedicated Utility equipment type still needs a "more western" name.
- **Rewards** Q3–Q4: whether money scales with Dust-up vs Showdown difficulty, and whether bosses roll from unique tables with guaranteed drops (quest loot stays quest-handled).
- **Moves, Items and Ducks** Q2–Q4: Ducks in the Moves folder vs a separate folder; 4-move cap validated at load (warn) or silently truncated; whether duplicate items are allowed.
- **Enemy AI** Q1: how much enemies know (first pass uses full knowledge).
- **Journal** open decisions: exact scenes permitting Journal access (Shootouts/minigames), controller glyphs and global/remappable tab shortcuts, final tab order and art direction. Settings use the shared preview/Apply/Revert policy on both the Journal tab and Main Menu overlay.
- **Features** NPC flavour: whether individual NPCs are tracked until the player embarks on a Trail.
- **Overworld Spawns**: what terrain tags and party compositions are allowed (content decision), and whether ambient wandering is ever justified.

## 6. Resolved deferred items (not open)

These items were marked deferred or out of scope in a source doc and have since landed. They are listed so stale wording is not mistaken for open work.

- **Actor Animations** — the commit-17a deferred items (Overworld animal runtime with normal maps, both player actors, cutscene performers, legacy-scene deletion) completed in commit 19. Still open: the `.ase` authoring tool, hit-frame unification with `FrameData`, and the legacy fallback path (kept intentionally for unregistered actors).
- **Rodeos doc** — the "Not yet implemented (Rodeos must tolerate their absence)" list (Cylinders/Chambers, Effects/afflictions, per-Round initiative re-roll, repositioning Moves, loot) is stale: all five exist now. `perLevel` scaling values and story Rodeo swaps remain open.
- **Encounters doc** — "Location-ambush and quest callers are still pending" is stale: Phase A proved the real Location-ambush round trip and Phase B wired the quest callers.
- **Overworld Spawns** — "final Zone geography provisional" is superseded by the owner-drawn canonical ASCII zone map (commit 20 preamble). Phase D item 6 implemented `SpawnData`, the seeded `OverworldSpawnDirector`, the visual-only actor, the `VisualSpawns` hierarchy and live party cleanup; only content/balance tuning and moving-party/wandering design remain deferred.
- **Inventory and Equipment** — several out-of-scope items landed: save serialization/migration, New Game reset and the settings/save service (saves, commits 14–15); buying/selling/Bank storage and map use (vendors, patches 1–7); equipment-granted Move/Ability loadouts (commit 11) and supported affix mechanics (commit 12). Its line saying equipment-granted Move/Ability loadouts are unimplemented is stale. Direct unequip, drag-and-drop, rich belt editing, player-selected loot and the other §2.5 rows remain.
- **Narrative and Session Coherence** — its out-of-scope list landed for quest rewards/level projection (Phase B item 9), recruitment/roster unification (Phase B item 10), the canonical Bank Robbery arc and the legacy `get_tree().current_scene` migration (Phase A). Mid-cutscene/combat saving, full asset lint for unwired arcs and extra backtracking scenes remain.
- **Location Vendors patch 7 / Phase D item 5–6** — the Wild-West-only pool/newspaper expanded to all six canonical Zones (Kipley Wilds, Cassidy Hills, Oakley Peak, Urie Prairie and Tillhill Marsh in addition to Wild West), the General Store sells Doctor's Kit and Frontier Cache Map, and two reachable secret Location caches exist (Snowline Cache and Causeway Cache); Gold Run is an ordinary always-visible town and the obsolete Canyon Cache Map offer was removed. All five Lazysprings vendors now have authored shopkeeper art, and Flairs plus dynamic visual parties are implemented. Other towns' vendors, production `secret_item` caches and further vendor art remain.
- **Journal** — settings and save management are implemented; the Main Menu Settings overlay and shared Apply/Revert policy shipped in Phase E item 2.
- **Overworld Map** — "Quest targets are not integrated yet" is stale: objective-keyed markers and the Quests/Map provider are implemented. Fog, Zone shading, decorative treatments, hints/legend and the optional art polish remain.
- **Shared Economy plan** — the poker integration and presentation out-of-scope items landed in D3–D4 (production entrance/wallet, Party-wallet settlement and persistence, per-Town card backs, presentation). Active-hand persistence, a second currency/escrow and new Zones/quests stay out of scope.
- **Generated Location Polish** — Phases 3–5 and the optional-in-contract work are implemented ("Remaining for Phase E: none inside the implementation contract"); only physical-controller acceptance and the optional solver/dynamic-animal work remain.
- **Next Steps "Deferred unchanged"** — "Poker integration" is done (D3–D4), and Phase D item 6 implemented dynamic visual parties, Flair and the five Lazysprings vendor art strips. The excluded affix backlog, vendor schedules/haggling/buyback, fog of war/fast travel, moving visual parties and manual visual/controller passes remain deferred.
- **Implementation Gaps §6 manual acceptance** — the Issues Phase 6 mouse/keyboard checks (backtracking, map purchase → Use → reveal, prologue saving, placeholder music, turn-order hover/tooltips, target indicator, Chamber indicator, inventory icon sizing, field-actor repositioning, Journal audio) are recorded as verified; Phase E item 7's non-controller 640×360 pass completed 2026-12-22 in [Phase E Manual Acceptance](Phase%20E%20Manual%20Acceptance.md); the physical gamepad/640×360 pass remains deferred.
- **Phase E exit gate (full `RunAll`, lint and clean exit)** — completed 2026-12-22: full `RunAll` passed with exit code 0, asset/content lint is green, the final full run exits with no shutdown/resource-leak warnings, the `EncounterMetrics` baselines were re-recorded and replay exactly, and the non-controller manual checklist is recorded in [Phase E Manual Acceptance](Phase%20E%20Manual%20Acceptance.md). Physical-controller acceptance remains deferred. Stats Phase 6 (2026-12-29/30) later re-recorded the `EncounterMetrics` baselines for D-16 balance (see the balance-tuning row in §1); combat's 23 suites, progression's 14 suites, and the complete unfiltered `RunAll` **122/122** pass.
- **Per-base weapon combat stats (Next Steps Phase C item 3)** — implemented 2026-12-21: every weapon base authors its own `baseStats` damage range, `magazine` and `ranges`; generation rolls base stats from those ranges and combat resolves per-weapon Magazine/ranges by `definitionId` with family fallbacks. Remaining work is balance tuning of the placeholder values.
- **Effect-bearing Move/Item content and equipment-granted Moves (Next Steps Phase C item 2)** — implemented 2026-12-21: `Laudanum`, `SmellingSalts` and `NettlePouch` consumables are sold at the Lazysprings General Store and carried by bandit belts; `Keep Your Head` (Pine Pitch Stetson) and `Smoke Out` (Six Feet Under Belt) are equipment-granted Moves; `TestEffects`, `TestActs`, `TestMoveGrants` and `TestContentLint` cover the payloads and grants. The `Draw`/`Claw` Move wiring from earlier is unchanged (`Claw` remains the declared animal-only exception).
- **Recorded encounter balance deviation (Next Steps Phase C item 4)** — closed 2026-12-21 by the authored balance pass: enemy HP raised (Pistolero 11, Cassidy Pistolero 12, guards 11–13, whisperers 9–10, riders 10–11, bulldozers 15–16, Deputy 10, Wyatt Garrett 48). Stats Phase 6 (2026-12-29) re-recorded the D-16 approved baselines after shifting non-Lasso actor/generated weapon base damage +5, capping actor Style/Sand at 2 (and high class Sand at 2), and adding AI Hit-quality previews; all eight current `EncounterMetrics` fixtures replay exactly with party victory (Wild West Raiders 5 turns/1 round, KipleyWildsWaylay 19/4, CassidyHillsStandoff 12/3, OakleyPeakStandoff 8/2, UriePrairieStandoff 10/2, TillhillMarshStandoff 14/3, Wyatt boss 6/1 victory, KipleyWildsStandoff 9/2). Story Rodeo swaps and further boss conditions remain unadded until a canonical quest needs them.

## 7. Maintenance

- This file lives at the root of `Docs/`. When a design doc adds, changes or resolves a deferral, update the matching row and its source link here in the same change.
- When an item is implemented, remove it from §1–§5 (or leave a short entry in §6 if the source doc still mentions the deferral).
- Do not use this register to reopen decisions or bypass the ordered work in [Post-Issues next steps](System%20Design/Iterative/Next%20Steps%20Implementation%20Plan.md#post-issues-next-steps-current-plan) or the gaps in the [Implementation gap register](System%20Design/Iterative/Implementation%20Gaps.md).
