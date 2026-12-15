# Issues Implementation Plan

This plan covers every open item in [Issues](../../Issues.md). It is ordered by dependency and risk: narrative/session correctness first, then deterministic content/economy fixes, then Shootout UI feedback, then audio/manual acceptance.

Working rules:

- Fix one subsystem per commit.
- Add a regression test for every deterministic fix; use focused suites during development and reserve full `RunAll` for the end.
- Keep 640×360 and physical-gamepad acceptance as the final manual phase.
- Move an issue to **Fixed** only with a test or explicit manual evidence; do not silently close policy decisions.

## Phase 0 — Triage and reproduction

- Reproduce or verify A1, U1–U9, C1–C2, N1–N5 and I1 against the current build.
- Capture the baseline 640×360 Shootout UI and a zoomed actor/Chamber scenario.
- Run the real map purchase → Inventory **Use** → `Discovery` path before changing map code.
- Confirm whether U7 and I1 are already covered by existing implementation; close those entries instead of rewriting working systems.
- Record the current controller/audio baseline for A2.

## Phase 1 — Narrative and session correctness

**Status: implemented.** Direct opening cutscene, end hold, reverse prologue exits, initial Finch checkpoint and the Main Menu pre-gate-save notice are in place. Focused suites pass: `TestPrologueFlow`, `TestNewGameReset`, `TestSaveRestart`, `TestContentLint`, `TestQuestTriggers`, `TestCutsceneState` and `TestSaveSlots`.

### N1 — Open New Game directly in the opening cutscene

- `SceneManager.startNewGame()` selects `Finch Pond` and transitions to the `cutscene` scene directly, not through a first Location load.
- The cutscene's `nextLocation` returns to Finch Pond after its fade.
- No intermediate Location scene is instantiated before the opening cutscene.
- Extend `TestPrologueFlow` and update `TestNewGameReset`/`TestSaveRestart` expectations.

### N2 — Hold the finished cutscene before returning

- End sequence: final shot → narrative commit → fade-out → explicit short hold/cleanup → Location change.
- Ensure the finished setting is not shown for a flash after fade completion.
- Add a timing assertion to `TestPrologueFlow`.

### N3 — Safe backtracking and gate recovery

- Gate prerequisite hints were removed on request: cutscene triggers stay silent when their beat is not live, and the Journal owns objective text.
- Add previous-Location exits to the five prologue scenes, requiring the current Location's cutscene to have played.
- Returning must not replay a cutscene, duplicate quest progress or skip a forward beat.
- Extend `TestPrologueFlow` with a forward → backward → forward route.
- Extend narrative lint to accept and validate reverse prologue exits while rejecting arbitrary targets.

### N4 — Initial tutorial checkpoint

- Write a safe initial Finch Pond checkpoint when New Game starts without an existing valid save.
- The checkpoint records Finch Pond, the start position, the tutorial selector and no played flags.
- Preserve New Game independence: do not overwrite an existing valid save before the first real boundary.
- Update save/new-game/restart tests that currently expect no save before the Overworld hand-off.

### N5 — Pre-gate saves

- Keep the fail-closed `narrative_inconsistent` audit; do not partially import a contradictory save.
- Surface the reason to the player through the Main Menu/Continue path.
- Document that these saves require New Game unless a separate salvage migration is explicitly requested.
- If salvage is later requested, preserve Party/vendor/discovery state while resetting quest/cutscene state, with dedicated migration tests.

Validation: `TestPrologueFlow`, `TestSaveGame`, `TestSaveRestart`, `TestNewGameReset`, `TestCutsceneState`, `TestQuestTriggers`, `TestContentLint`.

## Phase 2 — Inventory map behavior

**Status: verified and closed.** Existing implementation already does purchase → Inventory **Use** → `Discovery.useMap()`, consumes one copy and reveals `Gold Run`; the only work was proving it and tightening regression assertions in `TestVendorPersistence`. No production code change was needed.

### I1 — Map purchase and reveal

- Verify: buying adds the map, selecting it exposes **Use**, confirming consumes one copy, `Discovery` reveals `Gold Run`, and rejected/already-revealed uses consume nothing.
- If this is already correct, update the issue text and close it as expected behavior.
- Otherwise fix the Inventory action or `Discovery` bridge and extend `TestInventoryTab`/`TestDiscovery`.

## Phase 3 — Content and actor cleanup

**Status: implemented.** Squeky Rat actor data/assets/registry entries and the rat-only loot table are removed; the Wild West encounters now use the existing Pistolero raider content (`Canyon Raiders`, `Canyon Raider Camp`) with matching pool/newspaper/event copy. Shootout indexed actor ids now resolve weapon-specific idles; shotguns use the rifle idle and lassos use the base idle. Focused suites pass: `TestContentLint`, `TestActorAnimations`, `TestEncounterFlow`, `TestEncounterMetrics`, `TestNewspaper`, `TestVendorUI`, `TestVamooseFlow` and `TestPrologueFlow`.

### C1 — Remove Squeky Rat

- Remove the actor data, assets, registry entry, encounter/event/pool references and stale fixtures.
- Run `TestContentLint` plus encounter/pool tests; dangling references must fail lint.

### C2 — Weapon-specific Shootout idle

- Resolve shootout idles through `ActorAnimationService.idleForWeapon()`.
- Base `Idle` only for lasso; rifle idle for rifle/shotgun; fallback to base when mapping is missing.
- Extend `TestActorAnimations` and Shootout actor setup coverage.

## Phase 4 — Shootout UI and feedback

**Status: implemented.** Split into five commits:

1. **U1/U6 — Layout and turn visibility:** Move/Flee anchored right; Attack/Item icons hidden outside the player's turn.
2. **U3 — Inventory icon sizing:** party selector buttons use 24×24 portrait dimensions with compact themed margins.
3. **U4/U5 — Turn order feedback:** hover outlines the matching field actor and shows its stats; the tooltip resolves the real actor name without the spawn index.
4. **U2/U7 — Reposition and targeting:** clicking a field actor while the Move picker is open commits that column; targets get a distinct `Highlight` marker plus tint, separate from hover and armed-act tint.
5. **U8/U9 — Presentation and Chamber:** focus raises the acting/target fighters above bystanders; the current Chamber line refreshes after a shot; Reload/Jammed show explicit overlaid marks.

Validation passes: `TestShootoutUI`, `TestShootoutFocus`, `TestMultiTargetFlow`, `TestShootoutTurnTiming`, `TestEncounterFlow`, `TestInventoryTab`, `TestCharacterTab`. Manual 640×360 captures remain part of Phase 6.

## Phase 5 — Journal music

### A1 — Music starts while Journal is open

**Status: implemented.** `MusicPlayer.pause_for_journal()` pauses active playback and freezes the tail timer; `Journal.open()`/`close()` wire the hold and resume. `TestMusicPlayer` holds a paused tree past the tail deadline without a track change and verifies audio pause/resume, and `TestJournal` verifies the open/close music-provider calls.

## Phase 6 — Manual acceptance

**Status: reviewed mouse/keyboard checkpoints passed; physical controller acceptance deferred (2026-11-23).** Confirmed: backtracking, map purchase → Use → reveal, prologue save/Continue, opening/location placeholder music, turn-order hover/tooltips, target indicator, Chamber indicator, inventory icon sizing, field-actor repositioning and Journal audio. The final physical 640×360/gamepad pass remains for later, low-priority acceptance rather than a current implementation blocker.

- Journal audio for at least two minutes.
- Shootout layout, hover, tooltips, target feedback, depth and Chamber indicator.
- Cutscene opening/fade/backtracking.
- Map purchase → Use → reveal.
- Mid-prologue save/Continue.
- Controller navigation and audio transitions.

## Issue closeout

Every open item must end as **Fixed**, **Closed by decision**, or **Deferred** with owner approval. Update `Docs/Issues.md` with the commit and test/manual evidence for each.
