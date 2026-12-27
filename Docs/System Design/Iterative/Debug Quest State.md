# Debug Quest State

**Status: Phases 1–4 implemented (2026-12-21).** The debug engine, authored milestones, guarded setters, its test suites, the boot-time CLI, the in-game `F10` panel and the per-quest milestone content-lint coverage exist. Phase 4 added the catalog milestone-file/entry lint; no new scene keys or command types were needed for current quests.

## Purpose

Manual quest testing currently requires replaying the tutorial for every change. This tooling applies a specific quest state through the real domains, so a tester can start at any beat and later quests can be covered without new debug code.

**Goals**
- Jump to any authored milestone or ad-hoc objective state from a cold start.
- Objective-level granularity, including fork/join branches.
- Data-driven for later quests: a milestone file plus (optionally) a command type.
- Applied states must pass the real save audit, so autosave/Continue behave normally.
- Inert in release builds.

**Non-goals:** player-facing cheats; replacing `Tools/VerticalSliceQA.gd` (its hotkeys remain); auto-playing cutscenes or Shootouts.

## Architecture (implemented)

| Piece | Responsibility |
|---|---|
| `Globals/QuestDebug.gd` (autoload `QuestDebug`) | Validates and applies milestones/ad-hoc states, resets the session, imports quest/cutscene state, runs commands, optionally loads the entry scene, then audits the payload. `enabledOverride` is the test seam; otherwise `OS.is_debug_build()`. |
| `Data/Debug/QuestMilestones/<quest_id>.gd` | Authored milestones per quest (`data` dictionary). Missing data fails `validateAll()`. |
| `Data/Debug/QuestDebugCommands.gd` | Command registry (`recruit`, `fund`, `money`, `level`) with pure validation and domain-only application. Later domains add one branch. |
| `Globals/QuestFund.gd#debugSetFund` | Debug-only balance override; production still only writes through trail loot/spending. |
| `Tests/TestQuestDebugState` | Applies every milestone, asserts the expected state, proves each payload passes `SaveGame.validatePayload()`, and covers CLI parsing/execution, explorer/ledger projections and jump-scene resolution. |
| `Tests/TestContentLint` | Requires every catalog quest to own `Data/Debug/QuestMilestones/<quest_id>.gd` with matching `quest_id`, non-empty unique milestones, authored objectives/cutscenes, valid commands and supported scene entries. |
| `UI/Debug/QuestDebugPanel.tscn` + `.gd` | Debug-only `F10` modal owned by SceneManager's `DebugLayer` (layer 9): quest selector, authored milestone list, generic objective-DAG explorer, Apply/Apply & Jump, readable status and the session command ledger. Uses the shared `ModalPauseCoordinator`; inert outside debug builds. |
| `Tests/TestQuestDebugPanel` | Scene-run proof of the injectable panel contract and SceneManager's F10/Journal/Vendor modal policy, including fork/join objective toggling, jump enablement, failure feedback and the command ledger. |
| CLI (`QuestDebug._ready`) | Parses `--debug-*` user args, waits for the main SceneManager and its initial transition, applies the request, awaits the entry scene, and keeps autosave off unless `--debug-autosave`. |

### Milestone schema

```gdscript
{
  "id": "join_ready",
  "label": "Both branches done — join available",
  "completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery",
                           "raise_robbery_funds", "get_horses_from_texas_freedom"],
  "cutscenes": ["Arrival to Lazysprings", "Talk at Saloon",
                "Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape"],
  "commands": [
    { "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
    { "type": "money", "amount": 25 },
    { "type": "fund", "amount": 200 },
  ],
  "scene": { "key": "pregenerated_location", "location": "Lazysprings",
             "playerPosition": Vector2i(121, 43), "isTown": true },
  "notes": "Stand on the Lazysprings join trigger.",
}
```

- `completed_objectives` must be unique, authored and prerequisite-ordered; a full list completes the quest.
- `cutscenes` are validated against `Data/Cutscenes/<arc>/`; the file-level `cutscene_arc` (or a milestone override) is the single arc the save audit resolves.
- `commands` are validated before any state changes.
- `scene` supports `pregenerated_location` and `overworld`; other keys are rejected. Phase 4 found no authoring need for `location` or `wfc_location` session-context keys, so the supported set is unchanged.

### Commands and domain fields

| Command | Fields | Domain effect |
|---|---|---|
| `recruit` | `members: Array[String]` | `Party.recruitMember()` for each authored member key. |
| `fund` | `amount: int >= 0` | `QuestFund.debugSetFund(quest_id, amount)`; debug-only, no Trail history. |
| `money` | `amount: int >= 0` | Sets `Party.money` and emits `moneyChanged`. |
| `level` | `amount: int >= 1` | Sets the shared `Party.level`. |

Milestone domain fields are `completed_objectives` (imported through `Quests.importState` without fabricating rewards), `cutscenes` under the file/entry `cutscene_arc` (imported through the cutscene state), optional `scene` (`pregenerated_location` with `location`, `playerPosition`, optional `isTown`; or `overworld` with `chunk`/`tile`), plus the file-level `quest_id`, `cutscene_arc` and `milestones` array. Unknown command types or domain fields fail validation; later quest state belongs in this table and one command branch in `QuestDebugCommands`.

### Apply pipeline

1. `NewGameCoordinator.resetDomains(root, seed)` resets every domain. `seed` is forwarded to `Vendors`, `Locations` and `GeneratedLocations`: non-zero makes vendor stock and generated-session rolls repeatable for the run; zero uses fresh entropy each roll.
2. Earlier catalog quests are completed through the quest-state import, then the target quest gets its authored completed set (`Quests.importState`, so rewards are not fabricated).
3. Cutscene flags are imported for the milestone's arc (other arcs stay unplayed because the audit resolves played names under one arc).
4. Commands recruit members, set money/level and the separate fund.
5. Optional scene load via `Locations.enterTown/enterNonTownLocation` + `HelperFunctions.changeSceneWhenReady`, or `Overworld.setSpawn`; a pregenerated Location with a map anchor also seeds the Overworld re-entry spawn to that anchor.
6. The payload is exported and validated with `SaveGame.validatePayload()`; `success` is true only when the audit passes.


## Milestones authored

**Pistoleros Regroup:** `entry`, `complete` (all objectives, five prologue cutscenes flagged, gang recruited). Scene jumps are omitted because the prologue uses the legacy generic loader.

**Bank Robbery** (scene jumps included):

| Milestone | State |
|---|---|
| `arrived` | arrive objective, Arrival beat flagged, Lazysprings town |
| `planned` | plan objective, Talk at Saloon flagged |
| `funds_raised` | raise objective + fund 200 (no Trail history) |
| `horses_won` | horses objective + ranch cutscene chain flagged |
| `join_ready` | both forks complete, fund 200, standing on the join trigger |
| `joined` | prepare objective + Brewery beat flagged |
| `snakeflats` | travel objective + Arrival at Snakeflats flagged, outside the bank |
| `bank_robbed` | rob objective, money 525, bank chain flagged |
| `escaped` | escape objective + after-fight chain flagged, Lazysprings saloon door |
| `complete` | all objectives, After Robbery Saloon flagged, money 525 |

## Usage today

### In-game `F10` panel (Phase 3)

In a debug build, press `F10` to open/close the quest-debug modal from any non-transitioning scene where no other modal is open. The panel pauses the game through the shared `ModalPauseCoordinator`, closes on `ui_cancel` or a scene change, and refuses to open over the Journal or vendor menu (those modals likewise refuse to open over it). In release builds `F10` is inert. The panel provides:

- a quest selector populated from `QuestDebug.getQuestExplorer()`;
- the selected quest's authored milestones, with notes, objective count and formatted commands; **Apply** applies state in place, **Apply & Jump** also loads the milestone's authored scene (disabled when the milestone has no scene);
- a generic objective explorer for the selected quest: activate an objective (Enter/double-click) to toggle it with its full prerequisite closure; deselecting removes that objective and every dependent objective, keeping the selected list in a valid prerequisite order. **Apply & Jump** jumps to the resolved Overworld anchor of the latest completed objective with a map target (`QuestDebug.getObjectiveJumpScene()`);
- a command ledger showing recent session applications from `QuestDebug.getCommandLedger()` (sequence, quest/milestone or ad-hoc objective count, success/failure and applied commands);
- a status line for the last apply result; failure details remain in its tooltip.

### CLI (Phase 2)

Pass debug flags after `--`; the request is applied once the main SceneManager has settled, then the game waits for the entry scene transition:

```bash
# Skip the tutorial: after the prologue, in Lazysprings with the saloon plan open
godot --path . -- --debug-quest=bank_robbery:arrived

# Jump to the join beat (Lazysprings, join trigger)
godot --path . -- --debug-quest=bank_robbery:join_ready

# Jump to the bank street with deterministic vendor and generated-session seeds
godot --path . -- --debug-quest=bank_robbery:bank_robbed --debug-seed=4242

# Apply an ad-hoc objective prefix and stay where you are
godot --path . -- --debug-quest=bank_robbery \
  --debug-objectives=arrive_in_lazysprings,plan_the_continental_robbery \
  --debug-no-scene
```

| Flag | Meaning |
|---|---|
| `--debug-quest=<quest_id>[:<milestone_id>]` | Quest plus an authored milestone (required) |
| `--debug-objectives=<id,id,...>` | Ad-hoc prerequisite-ordered objective prefix (instead of a milestone) |
| `--debug-seed=<int>` | Vendor and generated-session seed override; `0` (default) uses fresh entropy per session/departure |
| `--debug-no-scene` | Apply state only; do not load the milestone scene |
| `--debug-autosave` | Keep autosave checkpoints on (default: off for debug sessions) |

Invalid or unknown debug flags print `[QuestDebug] <reason>` and apply nothing. On success the runner prints one line, e.g. `[QuestDebug] applied milestone 'bank_robbery:join_ready' and loaded 'pregenerated_location'; autosave=off`.

### Skipping the tutorial

Applying any `bank_robbery` milestone completes `pistoleros_regroup` first, because the apply pipeline completes every earlier catalog quest; the prologue's cutscenes stay unplayed because only the milestone's arc is imported. `--debug-quest=bank_robbery:arrived` therefore starts right after the prologue: Lazysprings, gang recruited, $25, saloon plan available. `pistoleros_regroup:complete` marks only the tutorial's own state and has no scene jump, so it is a code/test entry, not a play entry.

### Godot editor and VS Code

The editor has no per-run argument prompt. Run arguments are a project setting, not an Editor Settings entry: **Project Settings → General → Editor → Run → Main Run Args** (`editor/run/main_run_args`). Include the `--` separator in the field, because `QuestDebug` reads `OS.get_cmdline_user_args()`:

```text
-- --debug-quest=bank_robbery:join_ready
```

The value is saved into `project.godot` under `[editor]` (`run/main_run_args`) and applies to every F5/F6 run, so clear the field (or revert it) before committing. Flags entered without the leading `--` are treated as engine arguments and never reach the game.

A scene jump into a pregenerated Location that has an Overworld map anchor also seeds `Overworld.setSpawn()` to that anchor, so a later departure to the Overworld lands beside the Location instead of the default spawn. Interiors without a map anchor leave the spawn untouched.

For the VS Code debugger (`godotTools.*`), set `additional_options` in a launch configuration; the extension appends it after `--path`/`--remote-debug`, so the same `--` rule applies. `.vscode/launch.json` ships the presets from this section (the folder is gitignored):

```json
{ "name": "Godot: Debug quest (join beat)", "type": "godot", "request": "launch", "scene": "main", "additional_options": "-- --debug-quest=bank_robbery:join_ready" }
```

### From code

```gdscript
QuestDebug.enabledOverride = true   # tests/non-OS-debug harnesses only
QuestDebug.validateAll()
QuestDebug.applyMilestone("bank_robbery", "join_ready", { "apply_scene": true, "seed": 4242 })
QuestDebug.executeCliArguments(["--debug-quest=bank_robbery", "--debug-objectives=arrive_in_lazysprings,plan_the_continental_robbery", "--debug-no-scene"])
```

`applyMilestone` returns `{ success, reason, quest_id, milestone_id, report }`; `report` carries the reset, quest import, cutscene import, commands, scene and audit results. Applying always resets the previous state first.

## Extending for later quests

1. Add `Data/Debug/QuestMilestones/<quest_id>.gd` with milestone entries (at least `entry` and `complete`).
2. Reference existing commands; add a new command type in `QuestDebugCommands` only when the quest introduces new state.
3. Run `TestQuestDebugState` and `TestContentLint`: the suite applies every authored milestone and fails on any audit mismatch, while the lint enforces the milestone file and its authored schema for every catalog quest.
4. Add a scene entry when the beat is best tested from a specific Location; otherwise the milestone is apply-only.

## Remaining phases

- None. Phase 4 is complete; future quests extend the schema through the existing command registry and per-quest milestone file.

