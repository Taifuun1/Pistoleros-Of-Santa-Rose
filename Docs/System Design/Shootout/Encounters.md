# Encounters

How Shootouts are defined, launched and composed: encounter data, Dust-ups vs Showdowns, spawn sources (Overworld events, Location ambushes, quests) and bosses. Game-design rules live in `Docs/Combat.md` ("Encounters", "Rewards").

This is a design doc: it describes the intended design, and the implementation may lag behind it. Undecided design points are collected in [Open Questions](#open-questions).

## Requirements (from `Docs/Combat.md`)

- Shootouts happen three ways: **Overworld events** (multiple results based on chosen options), **Location ambushes** (randomly spawned, possibly with a visible indicator), **quest Shootouts** (scripted, prebuilt locations, predefined party compositions; player chooses when to start).
- Each Shootout is a **Dust-up** (attritional, numerous, mostly Locations) or a **Showdown** (difficult: quest fights, event results, player-activated Location fights).
- Flair variation naming used by the pre-Shootout popup is authored in [Names.md](../../Names.md#shootout-flair-names) and mirrored by `Shootout.FLAIR_POOLS` (dust-up, showdown and quest pools).
- Bosses: higher stats, unique enemies, game-warping Rodeos; boss fights can have non-standard win conditions (defeat a character, survive N turns, defeat the party); each boss should feel unique.
- Enemies: basic enemies take 2-4 gang members; stronger ones the full gang plus companions; regions lean on specific classes (see [Enemy AI](Enemy%20AI.md)).
- Fleeing is possible after 10 turns in Showdowns, instant in Dust-ups (see [Death Injury and Retreat](Death%20Injury%20and%20Retreat.md)).

## Current state

**Implemented** (metadata, typed launcher/return router, deterministic pool selection, win conditions and the shared per-Zone pool data/loader; Location-ambush and quest callers are still pending with those systems):

- Encounter metadata: `name`, `kind` (`dustup`/`showdown`), `playerTeamMode` (`party`/`authored`), optional `flair`, `flairPool` and legacy `flavor`, `background`, `lootTable`, `winCondition` and nested `teams`; the legacy flat format still resolves for explicit authored fixtures (`data.get("teams", data)`). `RatAmbush` is the default/debug encounter with full metadata.
- Party-controlled player teams: `Globals/PartyEncounterProjector.gd` replaces the player side of every `party` encounter with the active four-slot formation from `Party.getFightFormation()`, one member per selected column. Party encounter files carry no player team; enemy teams and metadata stay unchanged. `authored` preserves a declared team only for the explicitly designated two-member tutorial Shootout (`LittlehillApproach`: Walker and Gwyneth at columns 1 and 2) and direct rule fixtures. A malformed/empty formation is rejected without falling back to the old authored team.
- Shared Zone pools: `Data/Shootout/EncounterPoolData.gd` merges every authored `Data/Shootout/EncounterPools/<zone>.gd` file through `loadProductionPools()`, so one pool serves both the gameplay launcher and the vendor newspaper; `selectEncounter(zoneId, rng)` performs seeded weighted selection. Authored pools: `wild_west` (`WildWestRaiders`, `WildWestRaiderCamp`), `kipley_wilds` (`KipleyWildsPatrol`, `KipleyWildsWaylay`, `KipleyWildsStandoff` — commit 17, launched through a KipleyWildsEvents outcome), `cassidy_hills` (`CassidyHillsPatrol`, `CassidyHillsWaylay`, `CassidyHillsStandoff` — commit 20, launched through a CassidyHillsEvents outcome), plus the Oakley Peak, Urie Prairie and Tillhill Marsh pools added in Phase D item 5; every canonical Zone now has its own pool.
- Launcher: `EncounterRequest` validates the encounter path, canonical Zone, source, origin, progression and Trail snapshot. `SceneManager.launchShootout()` installs one pending request, captures the origin, connects `shootoutEnded` before the scene enters the tree, restores the origin once and clears the context. `Shootout._ready()` consumes the request exactly once; a direct scene run uses the debug `RatAmbush`, while a malformed production request is rejected instead of silently falling back.
- Win conditions in `ShootoutTurnManager`: `rout` (default), `defeat_actor { actorName }` (ends when the named character dies), `survive_rounds { rounds }` (checked at round rebuilds), and per-actor `hp_below { actorName, fraction | amount, stat?: "hp"|"maxHp", winner? }` (the named base actor crossing the threshold ends the fight; checked after damage resolves). Optional `winner` overrides the default winning side.
- Flair names: `Shootout.FLAIR_POOLS` resolves `flair`/`flairPool`/legacy `flavor` through `Shootout.resolveFlairText()`; SceneManager plays one `UI/Flair` popup before the Shootout swap, and the old in-combat start banner is removed (see [Flairs](Flairs.md)).
- Region-pool schema: `Data/Shootout/EncounterPoolData.gd` defines per-Zone weighted encounter references and newspaper visibility (patch 1 of [Location vendors](../Iterative/Location%20Vendors%20Implementation.md)); `loadProductionPools()` merges the authored `Data/Shootout/EncounterPools/*.gd` files, so the launcher and the newspaper read the same pools. Every canonical Zone publishes an authored pool, and an unpublished/missing Zone is never substituted with another one or with the debug `RatAmbush`.
- Tests: `Tests/TestEncounters.gd` validates every encounter file (sides, position ranges, one actor per column, max 4 copies, win condition shape), the metadata/legacy defaults and all four win-condition behaviors; it also covers pure Party player-team projection, one spawn per selected formation member at exact columns, rejection of malformed/empty formations and explicit `authored` exceptions, including the two-member Walker/Gwyneth tutorial. `Tests/TestEncounterFlow.tscn` covers request validation, deterministic pool selection, canonical Zone event dispatch, the real Overworld → Wild West Shootout → exact origin return path (including the boss route), and a real custom-selected four launching while the benched fifth stays out. `Tests/TestPrologueFlow.tscn` asserts the tutorial spawns exactly its two authored members without depending on the active party formation.

## Design

### Encounter data format

Extend the encounter files with metadata while keeping the actor layout:

```gdscript
# Data/Shootout/Encounters/RatAmbush.gd
var data = {
	"name": "Testing Encounter",
	"kind": "dustup",                  # dustup | showdown
	"flair": "Hold-up",                # explicit override, or omit to pick from flairPool/kind
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "res://Data/Shootout/LootTables/Bandits.gd",   # see Rewards doc
	"playerTeamMode": "party",                                   # party | authored
	"winCondition": { "type": "rout" },                        # rout | defeat_actor | survive_rounds
	"teams": {
		"enemy team": { "Bandits": { "Kipley Pistolero": { "positions": [1, 2, 3] } } }
	}
}
```

`Shootout.init()` resolves `party` encounters through `PartyEncounterProjector.projectEncounter()` before spawn planning or storing `encounterDataUsed`. An `authored` encounter retains its `player team` block; a `party` encounter must not carry one. Missing metadata defaults to `dustup` / pool flair / rout, while player-team mode is explicit and fails closed when invalid.

### Encounter launcher

Implementation follows the Scene Manager conventions (`Docs/System Design/Scene Manager.md`):

1. The caller (Overworld event outcome, Location ambush trigger, quest script) builds an `EncounterRequest` (or the options Dictionary that builds one) and calls `SceneManager.launchShootout(request)`.
2. The Scene Manager validates the request, captures the origin, installs exactly one pending request and connects `shootoutEnded` before the Shootout scene enters the tree.
3. `Shootout._ready()` consumes the pending request once. A null request means a direct debug run and uses `RatAmbush`; an invalid production request is rejected instead of substituting another encounter.
4. After the result screen is acknowledged, `shootoutEnded` restores the launch origin exactly once and clears the request/context. Vamoose-specific destination/loss routing remains a later commit (see [Death Injury and Retreat](Death%20Injury%20and%20Retreat.md)).

### Ambushes and random encounters

- Locations spawn ambush markers; interaction/proximity rolls an encounter from the region's encounter pool (`Data/Shootout/Encounters/{Region}/*.gd` or a pool list in region data).
- Composition: pools list enemy types with counts per party size (2-4 members for basic enemies, full-gang fights for stronger ones); positions within the pool file. Random Dust-ups resolve a flair from the dustup pool before the scene swap.

### Win conditions

`ShootoutTurnManager.checkBattleEnd()` currently only supports rout. Extend:

- `rout` — current behavior.
- `defeat_actor { actorName }` — battle ends when that actor dies (regardless of other survivors).
- `survive_rounds { rounds }` — player wins when `roundNumber` exceeds the count; checked at round rebuild in `Shootout._on_actor_done()`.
- per-actor `hp_below { actorName, fraction: 0.5, stat?: "hp"|"maxHp", amount?, winner? }` — quest-style condition (decided: quests can require getting a named character's HP/MxHP below a threshold); the named base actor crossing `fraction`/`amount` ends the fight, checked after damage resolves.

The manager reads the win condition from the encounter metadata passed into `Shootout.init()`. Win conditions are how quests vary fights — there are no mid-fight reinforcements (decided).

### Bosses

A boss encounter is a Showdown with: unique enemy actor files (higher stats, unique Rodeos), an optional AI script (see [Enemy AI](Enemy%20AI.md)), a non-rout win condition where applicable, and its own loot table. No special code beyond the above extension points — bosses are content, not systems. The first authored boss (commit 21) is `WyattGarrettShowdown` ("The Sheriff's Reckoning"): Wyatt Garrett (26 HP, `Iron Nerve` Rodeo, `WyattGarrett` priority script) and a reused-art Deputy against the three Pistoleros, with `hp_below` on Wyatt at `fraction: 0.5` so the fight ends on his break-off with both enemies still standing; it is deliberately kept out of the Zone pools.

## Files to create / modify

**Create**

- `Data/Shootout/Encounters/**/*.gd` — real encounter files with metadata, organized per region.
- `Tests/TestEncounters.gd`, `Tests/TestEncounterFlow.tscn` (implemented).

**Modify**

- `Shootout/EncounterRequest.gd` — validated launch contract (implemented).
- `Globals/Shootout.gd` — single pending request handoff, canonical `FLAIR_POOLS`, flair resolver and non-consuming encounter loader (implemented).
- `Shootout/Shootout.gd` — `init()` reads `teams` + metadata; `_ready()` consumes the request once with a direct-debug fallback through the shared encounter loader; win-condition checks (the old start popup is removed; Flairs precede the transition).
- `Nodes/Scene Manager/SceneManager.gd` — launch/return router (implemented).
- Location/Overworld/quest code — build an `EncounterRequest` and launch through the Scene Manager.

## Testing

`Tests/TestEncounters.gd`:

- Every encounter file loads, declares a valid `playerTeamMode`, carries no competing player team in `party` mode, resolves the active formation into one actor per selected starting column, keeps authored teams only for `authored` mode, and has valid enemy positions/actors/moves. The tutorial resolves exactly Walker and Gwyneth at columns 1 and 2.
- Old-format encounters (no metadata) still init with defaults.
- Win conditions: `defeat_actor` ends the battle on the right death; `survive_rounds` triggers at the right round; `hp_below` triggers when the named actor's HP/MxHP crosses the threshold, never on a side total.
- `Data/Actors/Animals/SquekyRat.gd` and its assets are removed and nothing references them.
- Request flow: a validated `EncounterRequest` launches the requested encounter; null in a direct scene run falls back to the debug encounter; invalid requests and duplicate results launch/return nothing. `Tests/TestEncounterFlow.tscn` also covers deterministic pool selection and exact origin return.

## Implementation order

1. ✅ Encounter metadata + `teams` nesting (backwards compatible).
2. ✅ Typed `EncounterRequest` launcher + SceneManager launch/return router.
3. ✅ Win conditions.
4. Region pools + ambush wiring: the shared Zone pool data and loader are implemented (`EncounterPoolData.loadProductionPools()`, `selectEncounter()`), and Overworld events launch through it — the `wild_west` pool (`WildWestRaiders`/`WildWestRaiderCamp`), the `kipley_wilds` pool (`KipleyWildsPatrol`/`KipleyWildsWaylay`/`KipleyWildsStandoff`) via a KipleyWildsEvents outcome since commit 17, and the `cassidy_hills` pool (`CassidyHillsPatrol`/`CassidyHillsWaylay`/`CassidyHillsStandoff`) via a CassidyHillsEvents outcome since commit 20. Location-ambush wiring and further Zone pools remain pending with those systems.
5. ✅ Combat-rule migrations (commit 4): max-HP fight starts with Trail-gated attrition, combined-stack bleed, Moves-only enemy AI with authored attack abilities such as `Draw` (Pistolero) and `Claw` (animal-only), per-actor `hp_below`, class-authored Jammed payloads, no on-hit effects on Miss, and Zone-aware loot.
6. ✅ First boss encounter content (commit 21): `WyattGarrettShowdown` with the unique boss actor, `Iron Nerve` Rodeo, `WyattGarrett` priority script, `hp_below` half-HP break-off, own loot table, a committed metrics fixture and the real launch/return route proof.

## Open Questions

1. ~~Is the old rat debug encounter still used?~~ — **decided**: keep the explicit debug encounter, but use the shared bandit loot table and Pistolero content; Squeky Rat data/assets are removed.
2. Do Location ambushes pick one encounter file per fight, or compose enemies from a pool at spawn time?
- Use predefined encounter files for party compositions
3. ~~Where do quest Shootout party compositions come from — the encounter file's `player team` block (current format supports it) or always the live `Party.party`?~~ — **decided**: ordinary/post-tutorial encounters use the active Party formation through `playerTeamMode: "party"`. Explicit `authored` teams remain only for the designated two-member tutorial Shootout and isolated combat-rule fixtures; later fixed-participant story fights would need an explicit authored override.
4. Do flairs have any gameplay effect (e.g. Hold-up = enemies act first) or are they purely presentational? (First pass: purely presentational.)
- Flavour
5. Should `hp_below` also support per-actor thresholds ("the boss under 25%") or is the side total enough? (First pass: side total only.)
- Should be hp below for a character, specifically for the boss
