# Phase E Item 7 — Manual Acceptance

**Status: ✅ Passed — 2026-12-22.** Verified by the project owner against commit `099cb45` at **640×360** with mouse and keyboard. This record covers the non-controller scope of Phase E item 7; physical-controller acceptance remains deferred by owner decision.

## Scope and setups

- **Natural New Game run** — fresh save slot via Main Menu → Saves → New Save → Back → New Game, used for the opening/prologue cutscenes, backtracking, Journal audio hold and mid-prologue Continue.
- **Shootout presentation run** — `godot --path . -- --debug-quest=bank_robbery:bank_robbed`, then walk right in Snakeflats to the Sheriff Ambush trigger.
- **Map reveal run** — `godot --path . -- --debug-quest=bank_robbery:complete`, then enter the Lazysprings General Store and purchase/use the Frontier Cache Map.
- Inputs checked: `W/A/S/D`, `F` interact, `J` Journal, `Esc` back/close, `Space`/`Enter` cutscene advance, and mouse clicks for UI/vendor/Shootout interaction.

## Checks

| Check | Flow checked | Result |
|---|---|---|
| Two-minute Journal audio hold | Opened the Journal in Finch Pond, left it open for 2:00, then closed it. Music paused without advancing the playlist or starting another track; closing resumed the same playback. | ✅ Pass |
| Mid-prologue Continue | Entered Pine Meadows, completed its cutscene, quit and relaunched, then chose Continue. Resumed Pine Meadows at the checkpoint with Gwyneth recruited, `find_aiyana` active and no replayed cutscene. | ✅ Pass |
| Cutscene fades and backtracking | Played the opening/prologue cutscene fades; walked Pine Meadows → Finch Pond → Pine Meadows. Transitions completed cleanly with no cutscene replay or stuck fade. | ✅ Pass |
| Shootout presentation | Loaded the Snakeflats Sheriff Ambush Shootout. Verified Flair transition, 640×360 layout, turn-order hover/tooltips, act/target highlights, damage numbers/HP bars, Chamber indicator, field-actor repositioning and result/return flow. | ✅ Pass |
| Map purchase → Use → reveal | Bought Frontier Cache Map for 120 from the Lazysprings General Store; checked the Use confirmation and Cancel behavior; confirmed use reported `2 destinations revealed` and consumed the map; verified the revealed cache markers on the Journal map. | ✅ Pass |

## Exclusions and remaining gate

- Physical-controller navigation and remapping remain deferred.
- Separate deferred visual reviews (Character, Inventory, Overworld Map, music, Location Vendors, Poker, and generated-Location overview controller work) are outside this pass.
- The automated Phase E exit gate completed after this manual record on 2026-12-22: full `RunAll` passed with exit code 0, asset/content lint is green, the final full run exits with no shutdown/resource-leak warnings, and the `TestEncounterMetrics` baselines were re-recorded and replay exactly.