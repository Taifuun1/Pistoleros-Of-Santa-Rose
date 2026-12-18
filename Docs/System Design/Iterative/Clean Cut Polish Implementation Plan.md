# Clean Cut Polish Implementation Plan

**Status: implemented (2026-12-18). All phases are complete: title/dead text/two-level bar (1), floating cut feedback, hit particles, completed-bar fade and per-cut marker speed-up (2/4b), harvest presentation (3), opening pause (4) and the documentation close-out (5).** The polish backlog entry lives in [Features](../../Features.md) and is removed once every phase lands. Clean Cut's domain contract does not change: `configure()`, the seven-field `finished` payload, one `finished`/`cancelled`, `presentResult`/`presentRefusal`, `resultDismissed` as the only close path, seeded bands, `baseYield + quality` bounds and the no-economy rule stay exactly as defined in [Generated Location Polish](Generated%20Location%20Polish.md) §12.2 and §13.

## Scope

Presentation-only work inside `Minigames/Herb Picking/`. `Location/Location Generation/LocationMapBase.gd` (`requestHerbHarvest`, `_onHerbHarvestFinished`, `blocksJournal`) and `Globals/TrailExpedition.gd` (`commitHerbHarvest`) are not modified. No new herb art, economy, save or quest changes.

Polish items, as authored in Features.md:

- Plant name only in the title; centred title.
- 1.5 s opening pause before the first sweep.
- Remove the interaction helper text and the "Cut x of y" counter.
- Floating cut-quality text spawned from the hit position on the bar.
- Hit particles on target.
- Harvest presentation: centred amount, quick count-up, per-herb pulse, accumulating herb icons replacing the static middle art.
- Two visible quality levels on the bar: green good, yellow great.

## Target scene

`HerbPicking.tscn` keeps the authored 240×240 `TextureRect` root (background + `Assets/UI/UI.tres` theme) that matches the other Minigames.

```
HerbPicking (TextureRect)
├─ Backdrop        dark scrim for theme-label legibility on the light art
├─ Title           Label, centred, plant name only
├─ HerbArt         TextureRect 72×72 close-up, cut phase only
├─ Track           ColorRect (20,168) 200×12
│  ├─ GoodBand     green, ±GOOD_HALF_WIDTH (0.11)
│  └─ PerfectBand  yellow, ±PERFECT_HALF_WIDTH (0.05), inset in GoodBand
├─ Marker          ColorRect 3×20, near-white so it reads over both bands
├─ HitBurst        CPUParticles2D, one-shot, silent until restart()
├─ CutTimer        Timer 0.35 s one-shot, spaces the cuts
├─ HarvestIcons    HFlowContainer, 6 icons per row, accumulates harvested herbs
├─ HarvestCount    Label, centred amount, pulses per herb
├─ Countdown       Label, centred 3-2-1 digits in the gap below the close-up
├─ Status          Label, centred: "Quality N" / "Harvest unavailable"
└─ Prompt          Label, bottom-centred: "INTERACT to continue" after the owner answers
```

New authored sub-scenes: `CutFeedback.tscn` (floating quality label, rise + fade, modelled on `Nodes/Item Number/ItemNumber.tscn` but tuned to ~10 px/0.5 s) and `HerbIcon.tscn` (`TextureRect` with a pop-in tween). `HerbArt` and every `HerbIcon` use the herb's single-frame `closeUpTexture`; the multi-frame `worldAnimation` sheet belongs to the world plant only.

## Knobs

| Constant | Value | Purpose |
|---|---|---|
| `START_DELAY` | 3 × 0.5 s | 3-2-1 opening countdown before the first sweep |
| `COUNTDOWN_STEP` / `COUNTDOWN_PULSE` | 0.5 s / 1.2 → 1 over 0.15 s | Countdown digit pace and pop |
| `INTER_CUT_DELAY` | 0.35 s | Replaces the inline timer between cuts |
| `CUT_SPEEDUP` | 0.9 per cut | Every later cut sweeps ~10 % faster |
| `FEEDBACK_RISE` / `FEEDBACK_LIFETIME` | 10 px / 0.5 s | Floating cut text |
| `BAR_FADE` | 0.3 s | Completed bar fades with the last hit burst |
| `COUNT_UP_STEP` | 0.05 s | ~0.6 s to count the maximum 12 |
| `COUNT_PULSE_SCALE` / `COUNT_PULSE_TIME` | 1.15 / 0.12 s | Per-herb pulse |
| Authored `HarvestIcons` | 144 px wide, 6 icons per row | `HFlowContainer` wraps and centres the accumulated icons |

Existing knobs stay: four cuts, 2.0 s first marker pass scaled by `CUT_SPEEDUP` per cut, ±0.05 perfect / ±0.11 good, seeded band centres, result = base 4 + 0–8 quality.

Feedback tints are read from the authored `GoodBand`, `PerfectBand` and `Marker` colours, so the floating text and the hit burst always match the bar. `HitBurst` authors its own 10-particle, 0.3 s one-shot burst.

## Phases

### Phase 1 — Title, dead text, two-level bar (implemented 2026-12-18)

- `_applyHerbPresentation()` writes the plant display name only; `Title` is horizontally centred across the panel.
- `_startCut()` no longer writes the interaction helper line; `_updateVisuals()` no longer writes "Cut x of y".
- `Band` becomes `GoodBand` (green) with an inset `PerfectBand` (yellow); both are children of `Track` and positioned from the authored track geometry.
- `Marker` moves to the near-white marks colour so it is visible over both bands.
- `_finish()` fades the completed bar out instead of snapping it off (Phase 2b).

**Exit gate:** `TestHerbPicking` covers the title, centred alignment, empty start text, the two band widths/colours and band containment; `TestExpeditionLocations` still passes.

### Phase 2 — Cut feedback (implemented 2026-12-18)

- `CutFeedback.tscn`/`.gd`: themed label with outline, `init(text, color, at)`; rises 10 px over 0.5 s and frees itself.
- Authored `HitBurst` one-shot `CPUParticles2D`; `_presentCutFeedback()` moves and restarts it at the hit position.
- `_resolveCut()` shows one floating label at the marker and bursts particles only for good/perfect, tinted by quality. The static cut-quality `Status` line is gone; `Status` waits for the result text.
- **2b — completed-bar fade.** `_finish()` no longer hides the bar instantly: `_fadeBarOut()` fades `Track` (and its bands) and `Marker` to zero alpha over `BAR_FADE` (0.3 s, the burst lifetime) and then hides them, so the bar and the last hit particles disappear together.

**Exit gate:** ✅ `TestHerbPicking` proves one feedback per cut with the expected text, colour and hit position, no burst on a poor cut, the authored one-shot configuration, `burstCount()` parity and automatic cleanup, and that the completed bar is still visible when the result opens but hidden once it has faded.

### Phase 3 — Harvest presentation (implemented 2026-12-18)

- `HarvestIcons` and `HarvestCount` are hidden until the result; `HerbArt` hides when the result starts.
- `_finish()` fades the bar, hides the static close-up, starts the harvest count-up from the local bounded result (so the amount and icons appear with the last cut even before any owner answers) and clears `Status` and `Prompt`; the quality line and acknowledgement prompt still wait for the owner.
- `presentResult()` writes `Status = "Quality N"` and the prompt; the node-bound count-up (started by `_finish`) adds one `HerbIcon` pop-in and one count pulse per unit until `quantity`. `isResultPresentationComplete()` is true once the last pulse settles.
- `presentRefusal()` keeps the readable refusal, cancels the count-up, hides the harvest amount and icons.
- `Progress` is renamed to `Prompt`; tests and this plan follow the node name.

**Exit gate:** ✅ `TestHerbPicking` proves the count reaches the committed quantity, the icons match, the pulse resets, the bar finishes fading, the harvest counts up without any owner response, refusals cancel and hide the harvest view and dismissal mid-animation is safe; `TestExpeditionLocations`, `TestBankRobberyFlow` and `TestTrailExpedition` pass.

### Phase 4 — Opening pause (implemented 2026-12-18)

- `_playing` (command accepted) is split from `_sweeping` (marker live). Only the first cut arms `START_DELAY`; later cuts sweep immediately.
- The opening pause is a 3-2-1 countdown: `START_DELAY = COUNTDOWN_STEP × 3` (0.5 s per digit). The `Countdown` label steps 3 → 2 → 1 with a quick scale pop, sits in the gap below the herb close-up so the cream digits never blend into the plant art, and hides when the sweep starts.
- The arm countdown runs in `_process` (`_armRemaining`), so a cancelled overlay never leaves a dangling timer. The inter-cut pause uses the authored `CutTimer` node (`INTER_CUT_DELAY`) instead of an inline `SceneTreeTimer`.
- `_gui_input()`/`_unhandled_input()` only resolve player cuts through `_canSweep()`; programmatic `_resolveCut()` keeps its `_playing` guard, so the four programmatic test drivers are unaffected.
- A cut (programmatic or not), completion and cancellation all hide the countdown.

**Exit gate:** ✅ `TestHerbPicking` proves the countdown starts at 3, steps to 2 and 1, the marker holds through the pause, clicks/INTERACT during it resolve nothing, the label clears when the sweep starts, and input resolves the cut once the sweep is live.

### Phase 4b — Per-cut marker speed-up (implemented 2026-12-18)

- `CUT_SPEEDUP` (0.9) is the scaling knob: `_cutDuration()` returns `CUT_DURATION * pow(CUT_SPEEDUP, _cutIndex)`, so the first pass is 2.0 s, then 1.8 s, 1.62 s and 1.46 s.
- `_process()` advances the marker by `delta / _cutDuration()`, so the sweep accelerates without touching the seeded band centres or scoring windows.

**Exit gate:** ✅ `TestHerbPicking` proves the first cut uses the base duration, the second scales by the factor and every later cut is faster.

### Phase 5 — Documentation close-out (implemented 2026-12-18)

- The polish section is removed from [Features](../../Features.md) and the plan is indexed there.
- [Generated Location Polish](Generated%20Location%20Polish.md) §12.2 and the [Content and Balance Catalog](../Content%20and%20Balance%20Catalog.md) knob row describe the landed presentation.
- [Testing](../Testing.md) records the landed coverage.
- Final sweep: `TestHerbPicking`, `RunAll -- Herb`, `RunAll -- ExpeditionLocations`, `RunAll -- TrailExpedition` and `RunAll -- BankRobbery`.

## Traceability

| Backlog item | Phase | Proof |
|---|---|---|
| Plant name only in the title | 1 | Title text equals the display name |
| Centre title | 1 | `horizontal_alignment` and full-width rect |
| 1.5 s opening pause | 4 | Marker static through the pause, early input ignored |
| Remove helper text | 1 | `Status` empty at start |
| Remove "cut of x" | 1 | No counter text is ever written |
| Floating quality text | 2 | `CutFeedback` at the hit x, rises and frees |
| Hit particles | 2 | Burst on good/perfect only |
| Amount in the middle | 3 | `HarvestCount` equals the committed quantity |
| Quick count-up | 3 | `isResultPresentationComplete()` |
| Pulse per herb | 3 | Pulse tween per unit, resets to 1 |
| Accumulating icons | 3 | Icon count equals quantity; static art hidden |
| Two quality levels | 1 | Good/perfect widths, colours, containment |
| Green good / yellow great | 1 | Authored band colours |

## Risks and decisions

1. **Close-up placement.** The herb close-up stays visible during cutting and is hidden once the result is presented; only the result replaces static art with accumulating icons.
2. **Count starts on completion.** The count-up runs from `_finish()` with the locally computed bounded result, so the harvest is always readable; a refusal cancels and hides it.
3. **Quality stays readable.** `Status = "Quality N"` preserves the documented held-result contract that quality and quantity are both readable; the centred number carries quantity.
4. **Completed-bar fade.** The bar fades over `BAR_FADE` (matching the hit-burst lifetime) and hides only after the fade, so the last cut's particles and the bar leave together.
5. **Shared-node boundary.** `CutFeedback` and `HerbIcon` are dedicated scenes instead of overloading `ItemNumber`, whose rise/lifetime is tuned for loot pickups.
