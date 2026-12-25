# Narrative and session coherence

**Status: implemented.** This document defines how supported Location selection, cutscene progress, quest completion and party recruitment/departure remain consistent across scene changes, saves and restarts. It covers transactional cutscene progress, silent story gates, typed Location resume, the cross-domain narrative save audit, production narrative/scene lint, and the real prologue scene/restart proof. Party Patches 1–5 add the validated `party/depart` shot, archived departed/rejoined members, and formation-aware narrative audits.

## Scope and invariants

- `Cutscene` owns committed played-cutscene state; a trigger only arms a cutscene.
- `Quests` and `Party` remain the only owners of quest and membership mutations. `Party` keeps currently available members in `party` and archived departed state in `_departedMembers`; `recruitMember()` restores archived state on rejoin, and `departMember()` removes the member from roster/formation without destroying their state. Commands are idempotent for replay/recovery.
- `Locations` owns the serializable resume context. `SceneManager` captures it only at safe boundaries and consumes it on Continue.
- `SaveGame` remains the only disk writer and validates cross-domain narrative state before committing any domain.
- No active cutscene shot, fade, actor node, pending encounter, combat state or animation state is serialized.
- The prologue ends before the canonical Bank Robbery quest. No synthetic “next quest” is invented to keep the Journal non-empty.

## 0. Canonical post-prologue state

There is no travel quest between the prologue and Bank Robbery. The production quest catalog contains the playable `pistoleros_regroup` tutorial and the data-only `bank_robbery` fork/join definition:

- `LittlehillGrove.gd` recruits Morrison, completes the tutorial and does not start a follow-up quest.
- `Tests/TestQuests.gd` expects both production definitions and the absence of a post-prologue travel quest.
- `Tests/TestQuestTriggers.gd` expects tutorial start plus five objective completions, with no fabricated follow-up entry, marker or signal.
- `bank_robbery` has no production entry trigger, so normal play does not start it automatically.

Do not add a replacement travel quest. Bank Robbery's own opening scene begins in Lazysprings.

## 1. ✅ Transactional cutscene progress

### Current behavior

`BaseLocation.playCutscene()` checks the story gate and arms playback without writing the played flag. `Cutscenes/Cutscene.gd` commits the flag only after the terminating shot, and only when no required quest or party shot failed. The flag therefore represents completed narrative state rather than merely triggered playback.

### Implementation contract

**`Globals/Cutscene.gd`**

- Add `commitPlayed(cutsceneName: String) -> bool`. It validates a non-empty authored name, sets `playedCutscenes[name] = true` once and returns whether it committed. This is the only writer of played flags.
- Keep `canPlayCutscene()` as the prerequisite query, but return `false` for an already-played cutscene as well as for an inapplicable completion. `_cutsceneData()` remains a read-only data loader.
- ~~Add `prerequisiteText(cutsceneName: String) -> String` for gate feedback. It returned the current objective text blocking the first applicable completion, or `"Watch the cutscene"` when the beat was live but unplayed.~~ **Removed (2026-11-26):** cutscene gates are silent; the Journal owns objective text, so the function and its world-space hint were deleted.
- Add `narrativeErrors(played: Dictionary, questStates: Dictionary, memberKeys: Dictionary, arc := "") -> Array[String]`, a pure payload audit. For every played cutscene it checks, in shot order:
  - `start`: the quest exists in `questStates`;
  - `complete_objective`: the objective is in that quest's `completed_objective_ids`;
  - `party/recruit` or `party/depart`: the member key is an authored member in `memberKeys` (save audits pass the union of current and archived member keys, because the played-cutscene map is not an ordered rejoin history; Party's current/archive split is authoritative).
  A missing cutscene data file or any missing effect returns a stable error. It must not read or mutate live Quests/Party state.

**`Cutscenes/Cutscene.gd` (the AnimationPlayer scene)**

- Add `narrativeFailed := false` and `narrativeCommitted := false`.
- When `advanceScene()` pops the terminating `null`, call `_commitNarrative()` once before starting Fade Out. `_commitNarrative()` calls `Cutscene.commitPlayed(Cutscene.cutsceneName)` only when no required quest/party shot failed. A failed or interrupted cutscene leaves the played flag false, so its trigger can be retried.
- `_playQuestShot()` and `_playPartyShot()` record real rejections in `narrativeFailed`. A command that is already in its target state is successful for transaction purposes, not a failure.

**`Globals/Quests.gd`**

Add read-only idempotence queries and use them from quest shots:

```gdscript
func isQuestKnown(questId: String) -> bool
func isObjectiveCompleted(questId: String, objectiveId: String) -> bool
func getCurrentObjectiveText(questId: String) -> String
```

A quest shot accepts either a successful mutation or the already-target state (`startQuest()` or `isQuestKnown()`, `completeObjective()` or `isObjectiveCompleted()`). Party shots accept either a successful command or the corresponding already-target result: `already_recruited` for `recruit` and `already_departed` for `depart`. Unknown ids, unknown actions and genuinely out-of-order commands still fail. A failed or interrupted cutscene leaves the played flag false so it can be retried.

**`Location/Locations/BaseLocation.gd`**

`playCutscene()` no longer writes `playedCutscenes`. It still checks `canPlayCutscene()`, sets the selected cutscene, fades, and loads the cutscene scene. `initLocation()` continues disabling triggers whose committed played flag is true.

### Transaction sequence

1. Trigger entered → prerequisite query passes → cutscene armed.
2. Scene plays; quest/party shots apply once or recognize their existing target state.
3. Terminating shot → commit the played flag exactly once.
4. Return to the Location; committed triggers disable and dependent exits unlock.
5. Any interruption before step 3 commits no flag and writes no checkpoint.

## 2. ✅ Visible, recoverable gates

Do not add a second quest-state flag or a parallel hint UI: the Journal owns objective text, and the world shows no interaction text; while a target is selected the director shows only the shared interact icon above the player.

**`Nodes/Interaction/LocationInteractionDirector.gd`**

While the closest target is selected, float the shared `Assets/Icons/Interact.png` icon (bobbing through `FloatingIcon`) above the player instead of rendering a world-space prompt label. Target selection and INTERACT behavior are unchanged; an empty `interactionPrompt` is still allowed and uses the same interact icon.

**`Nodes/Exit/Exit.gd`**

Change the base to `LocationInteractable` (still an `Area2D`) and call `super._ready()`. Keep automatic transitions for unlocked exits:

- `_on_exit_body_entered()` transitions only when `isUnlocked()` is true.
- While locked, exits are inert and **not** interaction targets. The blocking objective is shown in the Journal only; the shared floating arrow remains the world-space discovery cue.
- `activate()` never transitions while locked. When unlocked, `canActivate()` is false and the existing body-entered transition is the only route.

Only the five tutorial scenes instantiate this raw Exit scene, so TownExit/VendorExit behavior is unaffected.

**`BaseLocation.playCutscene()`** refuses a cutscene that is not live and renders nothing; the blocking objective lives in the Journal, and retrying the Littlehill Approach is the recovery path (the inert trigger is never a world-space label). The prologue now also has reverse Location exits that unlock only after the current Location's cutscene has played, so backtracking cannot skip a beat or replay a completed cutscene. The shared `Exit.tscn` renders a floating arrow marker (the same convention as Town/Trail exits), so the reverse exits at x≈420 on the top edge are discoverable.

**Entry beats and fight hand-offs (Bank Robbery).** Entry-tile beats play before their Location loads: the saloon/bank `SceneDoor.entryBeats`, the Lazysprings/Snakeflats chunk `locations` entries and the Trail Return confirmation route through `Cutscene.playEntryBeat()`, and the cutscene's `nextLocation` lands the player. A beat whose aftermath is a fight authors `nextEncounter` instead of a `nextLocation`: the ranch anchor plays `Texas Freedom Ranch` and hands straight off to the `TexasFreedomStandoff` Shootout, whose victory returns the party to the same anchor for the victory-gated `Ranch After Fight` trigger. The ranch therefore has no enterable Location; see [Bank Robbery Implementation Plan](Iterative/Bank%20Robbery%20Implementation%20Plan.md).

## 3. ✅ Typed safe Location resume

### Resume payload

Bump `Locations.STATE_FORMAT_VERSION` to 2. Its snapshot keeps the existing Trail fields and adds `resume`:

```json
"resume": {
  "sceneKey": "location",
  "location": {
    "location": "Pine Meadows",
    "playerPosition": { "x": 600.0, "y": 125.0 }
  },
  "currentQuest": "Pistoleros Regroup"
}
```

For `pregenerated_location`/`wfc_location`, `location` is the stable String id and `resume.playerPosition` is a separate `{x, y}` object. For the Overworld, `resume` is exactly `{ "sceneKey": "overworld" }`; the existing Overworld domain continues to own its exact position. All values remain plain JSON data. `captureResumeCheckpoint()` builds fresh String-keyed Dictionaries instead of serializing `exitTo`/scene Dictionaries directly (their keys may be StringName), and converts Vector2 positions to `{x, y}`; import converts them back to runtime Vector2 values.

**`Globals/Locations.gd`**

- Add `RESUMABLE_SCENE_KEYS := ["overworld", "location", "pregenerated_location", "wfc_location"]`.
- Add `captureResumeCheckpoint(sceneKey: String, playerPosition := Vector2.INF) -> bool`. It snapshots the current premade Location/selector into a private `_resume` value, using the actual player position when supplied, and rejects unsupported scene keys without mutation.
- Add `getResumeContext() -> Dictionary`, returning `{ "sceneKey": ..., "context": ... }` with defensive copies. Missing/old state returns the Overworld default.
- `exportState()` includes `_resume`; `importState()` accepts v1 (defaulting to Overworld) and v2, validates the entire candidate before mutation, restores `currentLocation`/`currentQuest` from the resume value, and resets them consistently on New Game.

**`Nodes/Scene Manager/SceneManager.gd`**

- `_recordSaveCheckpoint()` first calls `Locations.captureResumeCheckpoint(currentSceneKey, _currentPlayerPosition())`, then saves through `SaveGame` as before.
- Add `_currentPlayerPosition()` using the `location_player` group filtered to descendants of `get_current_scene()`; do not rely on the Overworld-only actor paths.
- Keep the existing leaving-Overworld checkpoint. After `_fadeIn()`, also checkpoint successful entries to `location`, `pregenerated_location` and `wfc_location`, because the new scene and its player position are then valid. Never checkpoint `cutscene`, `shootout`, `main_menu` or `vendor_room`.
- Preserve the reset-only leaving-Overworld suppression. New Game writes an initial Finch Pond checkpoint when no valid save exists; after the opening cutscene returns to the Location, the normal safe-boundary checkpoint takes over.
- `continueGame()` uses `Locations.getResumeContext()` after `loadSave()` and calls `change_scene(resume.sceneKey, resume.context)`. An absent/invalid context falls back to the Overworld; payload validation should make that fallback exceptional.

### Save version and migration

Bump `SaveGame.SAVE_FORMAT_VERSION` to **4** and add migration step `3: "migrateLocationResume"`. (History: the current format is **5**; the later `4: "migrateQuestEconomy"` step adds the quest-fund and Trail-expedition domains described in the [Bank Robbery Implementation Plan](Iterative/Bank%20Robbery%20Implementation%20Plan.md).)

- `migrateLocationResume()` sets `locations.formatVersion = 2`, installs `resume = { "sceneKey": "overworld" }`, and advances the payload to 4. It invents no quest, cutscene or Party progress.
- **Required existing-code fix:** `migrateMoveLoadouts()` currently writes `SAVE_FORMAT_VERSION`; pin that v2→v3 step to `3`, or it would skip the new v4 migration.
- `_auditLocations()` validates the Locations domain version and the complete resume shape, including allowed scene key, String/Dictionary location forms, selector type and finite position coordinates.
- `SceneManager.continueGame()` retains its current behavior for migrated saves because their resume context is Overworld.

## 4. ✅ Cross-domain narrative audit

Add `SaveGame._auditNarrative(payload)` after the Party/Quest/Cutscene audits. It calls `Cutscene.narrativeErrors()` with the payload's played flags, quest states and the union of Party current and departed member keys, returning `_fail("narrative_inconsistent")` on the first contradiction. Validation remains pure and runs before any domain import.

A pre-gate save whose ending is marked played while `find_morrison` or `regroup_pistoleros_of_santa_rose` is incomplete is rejected explicitly rather than silently accepted or “repaired” by fabricating completion. `migrationNotice("narrative_inconsistent")` tells the player the story state is incompatible and a New Game is required. Valid current saves need no repair.

## 5. ✅ Production narrative/scene lint

Extend `Tests/TestContentLint.gd` with `_testNarrativeContent()` and pure per-file checkers. It loads `QuestCatalog.tres` and walks `Data/Cutscenes` recursively with the existing `_gdFiles()` helper.

**All 93 cutscene files:**

- `data` and `shots` have the expected Dictionary/Array shape; each shot has a non-empty `object` and the required `data` payload.
- `quest` shots use only `start`/`complete_objective` and resolve quest/objective ids against the catalog. Completion objectives must belong to the named quest and may not repeat within one cutscene.
- `party` shots use only `recruit` and `depart`, resolving members through `Party.isAuthoredMember()` on a temporary Party instance without mutating live Party state. `TestContentLint` rejects unknown actions, unknown members and malformed party payloads.
- Unknown gameplay actions fail instead of becoming runtime warnings. Presentation-only shot types keep their existing schema and are not forced to name production assets yet.

**Playable prologue scenes only:**

- `setting`/`nextLocation` scenes exist, actors referenced by gameplay shots are present, and the Finch Pond trigger contains the New Game start position.
- Every exit target and `requiresCutscene` name resolves to the authored chain; the final Overworld exit has a valid chunk/tile.
- `QuestEncounterTrigger` quest/objective ids, encounter path and canonical Zone resolve; its objective is the one immediately preceding the final cutscene's completion.
- Every quest `map_target_id` resolves through the generated map manifest.

Do not require missing setting scenes, bespoke actors or music for the Bank Robbery/Stagecoach/other future arcs. Their schema and gameplay references are checked now; full asset/reachability validation becomes mandatory when an arc is wired into production. This avoids turning placeholder story data into false lint failures.

Add broken fixtures proving the checker rejects an unknown quest objective, an unknown recruit, a malformed shot, a missing prologue scene and an impossible exit requirement.

## 6. ✅ Real prologue scene-flow and restart tests

### `Tests/TestPrologueFlow.tscn`

Add one gated scene suite with its own SceneManager (`initialScene = ""`) and a test-specific save path. Use production scenes and signals, not direct `Quests.completeObjective()` shortcuts.

Helpers:

- `_awaitSceneKey()` with a frame ceiling, matching `TestEncounterFlow`.
- `_locationRoot()` returns the premade Location inside the generic `Location.tscn` wrapper.
- `_player()` finds the `location_player` descendant of the active scene.
- `_enterArea(area)` emits its real `body_entered` with that player, exercising both proximity tracking and the authored signal binding.
- `_finishCutscene()` disables the cutscene's automatic `_process`, then calls `advanceScene()` with a frame ceiling until the scene changes. It does not delete shots or call quest/party commands directly; presentation waits do not block the test.

Flow:

1. New Game → Finch Pond. Trigger and finish each cutscene, then use the actual exit to the next Location. Assert objective order, recruitment order and committed played flags.
2. In Littlehill Grove, enter the final cutscene and Overworld exit before the fight. Assert no scene change, no played flag and no transition; the locked exit remains inert with no quest label above it, while the Journal owns the `find_morrison` objective text.
3. Activate `LittlehillApproach`, acknowledge a real victory through `presentFightResults()`/continue, and return to Littlehill Grove. Assert `regroup_pistoleros_of_santa_rose` is current.
4. Finish the final cutscene. Assert the tutorial is completed once, Morrison is present, the played flag was committed at the end rather than at trigger time, and **no** `road_to_lazysprings` or other fabricated follow-up quest starts.
5. Use the Overworld exit and assert chunk #8#18/tile (27, 60).
6. At a mid-prologue safe checkpoint, spawn `Tests/PrologueResumeVerify.tscn` in a second Godot process with the test save path and expected Location/objective/roster. The child uses production `continueGame()` and proves the same Location, player position, quest state, recruits and played flags in a fresh process. Delete the test save afterwards.

The verify scene deliberately has no `Test` prefix, so `RunAll` cannot execute it without a save.

### Existing suites to extend

- `TestQuestTriggers`: played flag is absent immediately after `playCutscene()` and present only after the terminating shot; an inert cutscene trigger renders no world-space label; rejected quest/party shots never commit; idempotent replay does not duplicate progress; the final cutscene has no follow-up `start` shot and emits only the tutorial completion signal.
- `TestQuests`: the production catalog contains the canonical tutorial and the data-only Bank Robbery definition. Completing the tutorial leaves no fabricated active quest or marker, and Bank Robbery has no automatic start trigger.
- `TestCutsceneState`: played-flag snapshots and reset preserve committed flags; the in-flight cutscene transaction itself is never serialized.
- `TestSaveGame`: v3→v4 migration defaults to Overworld, v2→v3 still runs before v4, malformed resume shapes fail, and contradictory played/quest/member payloads return `narrative_inconsistent` with rollback.
- `TestNewGameReset`: the initial New Game checkpoint is written before the opening cutscene when no valid save exists, and the first safe Location boundary updates it.
- `TestSaveRestart`: existing Overworld restore remains unchanged and reports `migratedFrom == 4` for new files.
- `TestLocationResume`: a safe Location checkpoint returns through Main Menu → Continue to the same Location and position.
- `RunAll`: auto-discovers `TestPrologueFlow`; add it to the progression bundle. Update Testing.md only after the suite actually passes.

## 7. Implementation order and file map

1. ✅ **Remove the non-canonical placeholder:** `Data/Quests/Definitions/RoadToLazysprings.tres`, `Data/Quests/QuestCatalog.tres`, `Data/Cutscenes/Pistoleros Regroup/LittlehillGrove.gd`, `Tests/TestQuests.gd`, `Tests/TestQuestTriggers.gd`.
2. ✅ **Narrative transaction + idempotence:** `Globals/Cutscene.gd`, `Cutscenes/Cutscene.gd`, `Globals/Quests.gd`, `Location/Locations/BaseLocation.gd`, `Tests/TestQuestTriggers.gd`, `Tests/TestCutsceneState.gd`.
3. ✅ **Gate feedback:** `Nodes/Exit/Exit.gd`, `Nodes/Interaction/LocationInteractionDirector.gd`, `BaseLocation.gd`, interact-icon coverage in `TestQuestTriggers`; exits use the floating arrow only, the director floats the shared interact icon above the player with no world-space interaction text, and objective text stays in the Journal.
4. ✅ **Resume + migration + narrative audit:** `Globals/Locations.gd`, `Nodes/Scene Manager/SceneManager.gd`, `Globals/SaveGame.gd`, `Tests/TestSaveGame.gd`, `Tests/TestTrailState.gd`, `Tests/TestNewGameReset.gd`, `Tests/TestLocationResume.gd`, `Tests/TestSaveRestart.gd`.
5. ✅ **Production lint:** `Tests/TestContentLint.gd` with pure broken-fixture proof.
6. ✅ **Real scene/restart proof:** `Tests/TestPrologueFlow.{gd,tscn}`, `Tests/PrologueResumeVerify.{gd,tscn}`, then the relevant suites and `RunAll`.

No `.tscn` layout changes are required for the five prologue Locations. New scripts receive their normal Godot `.uid` files through the editor import pass.

## Acceptance and non-goals

The implemented contract covers: no post-prologue travel quest; transactional progress and silent story gates; contradictory narrative saves rejected before mutation; safe Location checkpoint/Continue in-process and in a fresh process; production narrative/scene lint with broken-fixture proof; and `TestPrologueFlow` driving the full prologue through real triggers, exits and the acknowledged Shootout without out-of-order or duplicate commits.

Explicitly out of scope: quest rewards/level projection, the canonical main quests themselves (the next is Bank Robbery), new Zones/bosses, mid-cutscene or mid-combat saving, full asset lint for unwired future arcs, and additional backtracking scenes. Legacy `get_tree().current_scene` player-lookup migration was completed separately in post-Issues Phase A through `Globals/SceneReferences.gd`. Party formation/membership persistence and cutscene departure are defined in the [Party Implementation Plan](Iterative/Party%20Implementation%20Plan.md); production story content still has no authored departure scene beyond the tested system seam.
