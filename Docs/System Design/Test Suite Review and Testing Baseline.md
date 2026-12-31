# Test suite review and testing baseline

This document defines what automated tests should accomplish in this project and records the central-suite review performed on 2026-12-31. It is a scope and quality baseline, not a run log. Use [Testing](Testing.md) for invocation, discovery, subsystem ownership, and historical run results. Use [System coherence](System%20Coherence.md) for the domain contracts that the highest-value integration tests should protect.

The review covered all 128 scripts in `Tests/`, including `RunAll.gd`, the two child-process `*Verify.gd` scripts, relevant scene wrappers, and the JSON baselines. The findings below describe the pre-remediation state observed during that static review; storage isolation, fail-closed baselines, assertion repairs, balance decoupling, consolidation, real-input UI coverage, bounded waits, and parallel execution were implemented afterward as recorded in section 10. Historical pass counts in [Testing](Testing.md) do not supersede a defect visible in the reviewed source; reconfirm each finding when remediating it.

## 1. Purpose of the test suite

The suite should provide timely, trustworthy evidence that a change preserves the game's rules, state ownership, player-visible workflows, and approved intentional baselines. It should catch regressions close to their cause while allowing legitimate content, balance, refactoring, and presentation work without unrelated test churn.

A useful test answers at least one of these questions:

1. **Correctness:** Does this rule produce the required result, including at boundaries and on invalid input?
2. **Coherence:** Do the real collaborators preserve ownership, transaction, lifecycle, and scene-routing contracts when connected?
3. **Persistence:** Does state survive export/import, migration, and a genuine process restart without loss, duplication, or partial commit?
4. **Interaction:** Can a player operate the critical UI path through the intended input, focus, and modal-routing mechanism?
5. **Intentional change detection:** Did an approved characterization fixture or production-balance contract change?

Tests are not a substitute for design review, content authoring, playtesting, accessibility review, or visual inspection. They should not exist primarily to restate implementation details, duplicate authored data, increase assertion counts, or freeze every incidental value.

## 2. Acceptance standard for every test

A test belongs in the automated suite only when it satisfies these criteria.

| Criterion | Required standard |
|---|---|
| Behavioral purpose | Name the rule, invariant, workflow, or intentional baseline it protects. A test that only proves code was called is insufficient. |
| Distinct failure signal | Explain what regression it catches that a lower-level or neighboring suite does not already catch. Shared setup does not by itself make tests redundant. |
| Independent oracle | Derive the expected result from the requirement, a small fixture, or an independent calculation. Do not compute the expectation by calling the same implementation under test. |
| Appropriate level | Use the lowest-level seam that exercises the behavior. Prefer a pure rule test over a scene test, but use a real scene when wiring or lifecycle is the risk. |
| Observable contract | Assert public outcomes, emitted signals, persisted state, routing, visible state, or documented geometry. Avoid private-field checks unless they are the explicit unit under test. |
| Determinism | Control random seeds, time, environment, and fixture ordering. A retry loop that eventually finds an interesting random case is not a substitute for a controlled branch fixture. |
| Isolation | Own temporary files, save roots, slots, generated outputs, global state, and cleanup. One test must not depend on execution order or damage a developer's data. |
| Fail-closed validation | A missing baseline, failed prerequisite, missing fixture node, or failed setup must stop dependent checks with a useful failure. Never auto-approve missing evidence. |
| Strong assertion | The stated condition must actually be necessary for the claimed behavior. Avoid `_check(true)`, broad `or` escape hatches, optional checks that silently skip, and nonempty-child proxies for specific views. |
| Diagnostic failure | Report the operation, expected reason/value, and observed result. Guard dictionary and array access after failed prerequisites so a regression does not become an unrelated scripting error. |
| Proportionate cost | Runtime, real-time sleeps, process launches, and broad production sweeps must buy coverage that justifies their CI and maintenance cost. |

Before adding a test, write one sentence in this form:

> Given [controlled state], when [one behavior or workflow] occurs, then [observable contract] holds, and [important state] remains unchanged.

If the final clause matters, assert it. Atomicity and refusal tests are incomplete when they check only the returned success flag.

## 3. Test categories and their scope

Use the category whose failure signal matches the risk. Do not turn every category into an end-to-end scene test.

| Category | What it should prove | What it should avoid |
|---|---|---|
| Pure rule/unit tests | Formulas, state transitions, legality, geometry, ordering, clamping, boundaries, malformed input, and exact reason codes using small synthetic fixtures. | Production catalogs, scene setup, real-time waits, and unrelated autoloads. |
| Domain/service tests | Atomic commands, ownership, conservation, idempotence, refusal without mutation, snapshot round trips, reset, and signals using real domain collaborators where practical. | A second test-local implementation of the service or persistence coordinator. |
| Content validation | Schema, stable ids, unique names, valid references, reachable content, legal value ranges, required acquisition paths, and broken-fixture “teeth” proving the validator rejects bad data. | Exact content counts or tuning values unless they are explicit design requirements; source-code substring searches as a substitute for loading and validating behavior. |
| Scene/integration tests | Real scene loading, autoload wiring, encounter launch/return, one-shot result commits, transition guards, cleanup, pause/modal ownership, and critical player workflows. | Repeating every pure-rule permutation; forcing outcomes so aggressively that the claimed workflow is no longer exercised. |
| Persistence tests | Versioned snapshots, migrations, audit/rollback, slot isolation, New Game reset, and Continue in a genuinely fresh process. | Normal `user://` data, test-local disk formats, partial reset checks presented as complete reset proofs. |
| Headless UI tests | Production Control hierarchy, visibility, labels, enabled state, focus, input consumption, viewport containment, non-overlap, scrolling, and state-to-view projection. | Direct signal emission as the only proof of player interaction; deep node paths and exact cosmetic copy where semantics suffice. |
| Characterization/golden tests | Deliberately approved exact production outcomes, seeded generation, save compatibility, or visual references. | Silent baseline recording during ordinary verification; mixing many exact production values into unrelated mechanics tests. |
| Statistical tests | A small number of meaningful distribution or weighting properties with controlled RNG and justified tolerances. | Statistical sampling as the only coverage of individual branches; tight bounds that depend on incidental RNG call order. |
| Performance tests | Explicit budgets tied to a supported environment, plus informational measurements recorded separately from correctness. | Machine-sensitive wall-clock bounds presented as universal gameplay contracts. |
| Manual/visual QA | Feel, animation quality, legibility, actual font rasterization, shaders, occlusion, controller feel, accessibility, and exploratory play. | Using manual inspection to excuse missing deterministic rule or critical-path automation. |

### Choose the lowest sufficient seam

- If a damage formula is wrong, a small resolver fixture should fail; an entire Shootout scene should not be required to diagnose it.
- If encounter return routing is wrong, a real SceneManager integration test is appropriate; a pure resolver test cannot prove it.
- If a tooltip handler is wrong, a component test is sufficient. If clicks do not reach the tooltip, the test must use Godot's input pipeline.
- If a save migration is wrong, test the real `SaveGame` coordinator. Testing a local dictionary copier gives false confidence.
- If current weapon damage is the approved value, that belongs in content/balance characterization. A quest reward test should instead prove that the exact authored item instance is granted once and remains intact.

## 4. Highest-value behavior to test

### Priority 0: correctness and loss-prevention invariants

These tests deserve the most maintenance because failures can corrupt a run, duplicate value, lose progress, or soft-lock play.

1. **Ownership and conservation**
   - Money is conserved across purchases, sales, Bank transfers, Poker, rewards, and cancellations.
   - An item instance exists in exactly one ownership location: carried stack, equipment, belt reservation reference, Bank, or committed reward.
   - Failed, cancelled, repeated, or malformed commands cannot duplicate items, consume unrelated stacks, or pay twice.
   - Overflow and capacity refusal follow the designed all-or-nothing or explicit-overflow policy without silent loss.

2. **Atomicity and idempotence**
   - Validate the complete command before committing any domain.
   - On refusal, compare the full relevant before/after snapshot, including counters, signals, reservations, quest availability, and held retry state.
   - Repeating completion, acknowledgement, settlement, or scene return has no additional effect.

3. **Persistent-state coherence**
   - Every persistent domain exports, imports, migrates, and resets through the canonical coordinator.
   - Invalid payloads leave the live session unchanged.
   - A fresh process restores authoritative state rather than transient nodes, animations, or modal state.
   - New Game restores the canonical initial state, not merely a few visible fields.

4. **Critical lifecycle and routing**
   - New Game, Trail start/end, encounter launch, victory/flee/Vamoose, Location return, and minigame return reach the correct destination exactly once.
   - Launch/load failures preserve a recoverable origin and do not commit results.
   - Transition and modal guards prevent double input, leaked pause state, and unintended background interaction.

5. **Progression without soft locks**
   - Encounters terminate within a logical turn budget.
   - Events can be chosen, acknowledged, retried after capacity refusal, or deliberately abandoned according to the contract.
   - Generated Locations remain traversable and every required objective remains reachable.

6. **Content integrity**
   - All referenced resources exist and resolve to the intended stable id.
   - Validator tests include malformed fixtures that prove each important rule can fail.

### Priority 1: rules, boundaries, and player interaction

- Damage, healing, derived stats, Cylinder patterns, effects, initiative, and AI selection using independent fixtures.
- Minimum/maximum values, empty inputs, zero and negative amounts where illegal, exact capacity boundaries, duplicate ids, and malformed snapshots.
- Failure reasons, not merely `success == false`, when callers or UI depend on distinct reasons.
- Same-seed determinism and global-RNG isolation where reproducibility is a contract.
- Production data projected into Journal, Inventory, event, vendor, and Shootout views without becoming a second source of truth.
- Keyboard, mouse, and controller smoke paths for each major modal, including disabled-input rejection, focus ownership, cancellation policy, scrolling, and restoration after close.

### Priority 2: targeted presentation and compatibility evidence

- A small set of visual goldens for font clipping, scaling, z-order, and overlays that headless geometry cannot prove.
- Exact asset dimensions, animation frame counts, text copy, or layout pixels only when they are explicit presentation contracts.
- A limited set of seeded world-generation and encounter baselines, updated deliberately and accompanied by invariant checks.
- Informational benchmarks and distribution reports separated from correctness gates unless a supported budget is intentionally enforced.

## 5. Balance and content-value policy

### Numeric literals are often correct in mechanics tests

A small test-owned input and exact expected result is an independent oracle. For example, `Tests/TestActs.gd:175-183` authors a fixture item with `baseAmount: 5` and verifies five points of healing. That tests a rule, not the current Paregoric balance. Similar worked examples in `TestDamage`, `TestTargeting`, `TestActorShadow`, and the core portions of `TestEffects` should be retained.

### Production tuning should not be repeated across behavior suites

The brittle pattern is: load production content, execute an unrelated workflow, and assert a copied current stat, price, count, weight, or HP result. `Tests/TestQuestRewards.gd:44-50`, for example, makes reward-grant coverage depend on Widowmaker's current `revolverDamage == 25`. A legitimate weapon rebalance should not require changing the quest-reward transaction test.

Use this decision table:

| Situation | Recommended expectation |
|---|---|
| Testing a formula | Use synthetic inputs and independently calculated exact outputs. |
| Testing that a definition is copied or granted | Compare identity and complete preservation against the authored definition; do not duplicate each tunable field as a literal. |
| Testing a schema | Assert required fields, types, ranges, uniqueness, and references. |
| Testing a documented global rule | An exact constant is appropriate when the constant itself is the contract; keep one authoritative test. |
| Approving current production balance | Put exact values in a clearly labeled content or characterization baseline with deliberate updates. |
| Testing relative behavior | Assert ordering, bounds, conservation, or before/after deltas rather than incidental absolute values. |
| Testing a UI projection | Use a controlled view model or production integration fixture, then assert semantic values rather than unrelated catalog tuning. |

Do not replace every literal with a lookup from the same function under test. That converts an oracle into a tautology. Reading authored data is appropriate for identity/copy tests; independent fixtures remain necessary for formulas.

### Content counts need a stated reason

Require an exact count only when the count is itself an approved requirement, such as four formation slots. Otherwise validate every discovered entry and require the expected minimum or explicit membership. Adding a valid Zone, Supply, cutscene, or vendor offer should not fail a generic schema test merely because the catalog grew.

## 6. Redundancy and deletion policy

Two tests are not redundant merely because they use the same fixture, call the same method, or fail after the same balance edit. They are redundant when they assert the same observable contract at equivalent seams and provide the same actionable failure signal.

Before deleting or merging a test, ask:

1. What unique regression becomes invisible if this test is removed?
2. Does it test a different layer: resolver, domain command, persistence, scene wiring, or player input?
3. Can its unique case move to a cheaper suite without losing the real collaborator that matters?
4. Is it an intentional characterization fixture rather than a mechanics test?
5. Does it duplicate only setup and expected literals, in which case a shared fixture or table-driven cases may solve the maintenance problem without deleting coverage?

Prefer consolidation in this order:

1. Delete dead and tautological assertions.
2. Strengthen permissive or misleading assertions.
3. Table-drive repeated cases with distinct inputs.
4. Share fixtures and input/wait helpers.
5. Move unique assertions to the lowest sufficient suite.
6. Delete a whole suite only after its useful production-path coverage exists elsewhere.

The following apparent overlaps should generally remain because their failure signals differ:

- `TestCamping` versus `TestMealProjection`: Camp lifecycle versus canonical projection.
- `TestBankRobberyContent` versus `TestBankRobberyFlow`: static content gates versus end-to-end wiring.
- `TestEventOutcomes`, `TestEventSession`, and `TestEventPopup`: outcome application, session state, and presentation/input.
- `TestSaveGame`, `TestSaveSlots`, and `TestSaveRestart`: service behavior, menu flow, and fresh-process restoration.
- `TestShootoutSceneFlow`, `TestVamooseFlow`, and `TestShootoutLoot`: scene outcomes, Vamoose policy, and overflow acknowledgement.

## 7. UI testing baseline

### Current approach

`Tests/RunAll.gd:126-150` launches every suite with `--headless`. Most UI coverage instantiates production scenes, calls view methods, and inspects visibility, parsed text, textures, modulation, theme properties, child counts, focus, rectangles, and minimum sizes. `Tests/TestShootoutUI.gd:71-179` is representative. `TestPokerPresentation`, `TestSupplyHUD`, `TestEventPopup`, and the Journal suites contain useful geometry and state coverage.

Interaction is divided into three levels:

1. Direct method calls or private-state manipulation.
2. Direct `pressed.emit()`, `mouse_entered.emit()`, `gui_input.emit()`, `_unhandled_input()`, or `_gui_input()` calls.
3. Real `Input.parse_input_event()` or movement-action injection, as demonstrated by `TestEventPopup`, `TestLocationEventFlow`, `TestEncounterFlow`, `TestOverworldMapTab`, `TestJournal`, and `TestGeneratedLocationFlow`.

The first two levels are useful for deterministic component tests but do not prove mouse hit-testing, disabled-control rejection, input consumption, or complete focus routing. The third should be used for critical interaction smoke paths.

There are no automated UI screenshot/pixel-golden assertions. Overworld PNG comparisons test generated map images, and the optional WFC capture is not a UI comparison. Most layouts assume the fixed 640×360 viewport in `project.godot`.

### Required UI coverage by risk

Every major interactive screen should have:

- One production-scene construction test with real theme/resources.
- One state-to-view test for normal, empty, unavailable, error, and long-content states where applicable.
- Semantic assertions for visibility, enabled state, selected/focused control, and user-facing reason.
- Viewport containment, non-overlap, minimum-size, and scroll-extent checks for content that can overflow.
- One real-input smoke path through the primary action and close/cancel path.
- Modal tests proving background input is blocked, focus cannot escape unintentionally, and closing restores the previous focus/pause state.
- Keyboard and controller coverage where those input methods are supported.

Avoid relying on deep node paths and exact copy for every assertion. Use semantic lookups or stable test ids for important controls. Exact text is appropriate for a small number of copy contracts, not as the default way to identify behavior.

Add a small visual-golden set for risks that properties cannot catch: bitmap-font clipping, missing glyphs, scaling, shader output, occlusion, and overlay dimming. Do not convert the entire suite to screenshots; geometry and state tests remain cheaper and more diagnostic.

Replace fixed frame/sleep assumptions with signals or condition-based waits with deadlines where possible. Real-time animation tests should retain a small number of explicit timing contracts rather than making every UI test wall-clock dependent.

## 8. Review findings

### 8.1 Immediate correctness and safety findings

| Finding | Evidence | Required action |
|---|---|---|
| Vendor navigation test does not parse, so its checks cannot execute. | `Tests/TestVendorNavigation.gd:232-233` splits an ordinary quoted string over a physical newline. | Fix the parse error and run the scene before relying on its coverage. |
| Persistence tests can delete real developer saves and slots. Process isolation does not isolate `user://`. | `Tests/TestSaveSlots.gd:31,93-114`; `Tests/TestSaveGame.gd:669-744`; `Tests/TestSaveRestart.gd:356-363`; `Tests/TestNewGameReset.gd:225`; `Tests/TestSecretClaims.gd:126`. | Introduce test-owned save roots and slot-index paths; never wipe shared storage. |
| Missing baselines are recorded and accepted during normal tests. | `Tests/TestEncounterMetrics.gd:64-80` and analogous blocks; `Tests/TestLocationOverviewProjection.gd:175-187`; `Tests/TestLocationOverviewDecoration.gd:106-119`. | Fail when a required fixture is missing. Record only through an explicit update mode or maintenance command. |
| A missing production loot-table path is pinned by tests and production, and dependent checks are unguarded. | `Tests/TestEventCatalog.gd:304-329`; `Data/Events/Overworld/KipleyWildsEvents.gd:36,86`; only `KipleyWildsWeaponOrEquipment.gd` exists, not the referenced `...Double.gd`. | Resolve the content defect, validate preparation success, and stop dependent checks cleanly on failure. |
| `TestVendorPersistence` tests a test-local save coordinator rather than production `SaveGame`. | `Tests/TestVendorPersistence.gd:107-169` says the save service does not exist and defines its own partial format/commit sequence. | Port useful vendor/discovery atomic-import cases to the real coordinator, then remove the local implementation. |
| CLI tests require known defects to remain present. | `Tests/TestOverworldMapCli.gd:33-39,53-54` requires incomplete chunks and seam overlaps to fail strict modes. | Use controlled valid/invalid fixtures or mark temporary known-issue characterization separately from the permanent CLI contract. |

### 8.2 Balance and content coupling

| Area | Examples | Improvement |
|---|---|---|
| Production Move/item stats in resolver and reward tests | `Tests/TestActs.gd:228-265`; `Tests/TestQuestRewards.gd:44-50`; production payloads repeated in `Tests/TestEffects.gd:466-500`. | Keep independent mechanics fixtures. Centralize production payload execution and exact stats in content characterization. |
| Exact Cylinder magazines and AI scores/thresholds | `Tests/TestCylinders.gd:298-316`; `Tests/TestEnemyAI.gd:205,259-274,321`. | Test pattern/scoring rules with synthetic values; isolate approved production tuning. |
| Prices, stock, and money arithmetic repeated across layers | `Tests/TestInventory.gd:128-137,152,183`; `TestVendorData`, `TestVendorStock`, and `TestVendorUI`. | Keep one pricing/content authority and one transaction test per distinct behavior; share fixtures rather than literals. |
| Resource counts, stacks, rarity, and conversion values mixed with transactions | `Tests/TestResourceEconomy.gd:14-19,128-136,434-463`. | Preserve atomicity, capacity, and no-double-settlement tests; move catalog snapshots to content coverage. |
| Hard-coded content counts in lint/catalog tests | `Tests/TestContentLint.gd:250,269-300,1348`; `Tests/TestZoneCatalog.gd:56`; `TestOverworldLocations` and `TestOverworldMapGeneration` contain similar count coupling. | Validate all entries and explicit required membership; exact counts only for approved fixed-size contracts. |
| Exact presentation values | `Tests/TestCharacterSheet.gd:156-181`; `Tests/TestDialogLayout.gd:35-64`; repeated tooltip/copy checks in Character and Move-grant suites. | Keep semantic formatting and geometry contracts; centralize intentional copy/art baselines. |
| Statistical fixed-seed sweeps used broadly | `TestItemGeneration`, `TestLoot`, `TestOverworldSpawns`, and `TestLocationEventPlanner`. | Control individual branches with injected RNG; retain fewer statistical smoke/characterization checks. |

`TestSupplyRules`, `TestEncounterMetrics`, seeded generation suites, and documented Poker presentation baselines are intentional characterization candidates, not automatic deletion candidates. Label and maintain them separately from mechanics tests.

### 8.3 Dead, weak, or misleading assertions

| Finding | Evidence | Required action |
|---|---|---|
| Seed-variation result is computed but ignored; final assertion always passes. | `Tests/TestTurnOrder.gd:206-213`. | Assert the intended variation property or remove the dead loop. |
| Legacy encounter projection check is tautological. | `Tests/TestEncounters.gd:340`. | Exercise the real projection or remove the assertion. |
| AI Dust-up and fallback checks permit incorrect outcomes. | `Tests/TestEnemyAI.gd:405,420`. | Require the controlled expected branch and a concrete legal fallback. |
| Duplicate checks add no new signal. | `Tests/TestSupplyRules.gd:442-443`; `Tests/TestSupplyTriggers.gd:208-209`. | Remove duplicates. |
| Double-dispose uses `_check(true)`. | `Tests/TestOverworldMapProjection.gd:177-178`. | Assert post-dispose state/idempotence through the real API. |
| “No topology inputs” test never changes topology inputs. | `Tests/TestLocationOverviewDecoration.gd:68-78`. | Vary discovery/layout/topology and assert decoration identity remains unchanged. |
| A replay seed is generated again without a new assertion. | `Tests/TestHerbReachability.gd:18,42-53`. | Reuse the replay result or remove the third generation. |
| Mid-animation feedback check silently skips if feedback ended early. | `Tests/TestSupplyHUD.gd:196-201`. | Observe a required intermediate state or fail if it cannot be observed. |
| Scrollability assertion is satisfied merely by having a child. | `Tests/TestSupplyHUD.gd:227`. | Assert overflow and actual keyboard/controller scrolling to the final row. |
| Explosion restart does not prove a re-armed second burst. | `Tests/TestExplosionEffect.gd:50-61`. | Track distinct burst starts/completions and exactly-once finish signals. |
| Rodeo popup coverage permits no popup. | `Tests/TestRodeos.gd:142-145`. | Require the popup contract or rename/re-scope the test. |
| Camera-footprint characterization compares test-local calculations rather than production camera/map behavior. | `Tests/TestWFCCharacterization.gd:33-53`. | Exercise the production footprint or remove the duplicate calculation. |
| InputMap axis checks ignore direction; event-count checks do not prove keyboard plus controller. | `Tests/TestInputMap.gd:44-60`. | Assert `axis_value` and required event types/bindings explicitly. |
| Hidden-secret focus assertion has an escape hatch. | `Tests/TestOverworldMapTab.gd:766`. | Require both no focus target and no visible marker as appropriate. |
| Empty/unavailable Journal states are inferred from any children. | `Tests/TestJournal.gd:349-357`. | Assert the actual state view, message, and visible content. |
| Setup failures are warnings rather than failed prerequisites. | `Tests/TestSaveGame.gd:889-897,910-913,953-954`. | Fail immediately with fixture context. |
| Content lint ignores a non-Array effect collection instead of reporting a schema error. | `Tests/TestContentLint.gd:2148-2150`. | Reject the wrong type and add a broken-fixture proof. |

Source-text assertions in `TestOverworldEvents`, `TestEventCatalog`, `TestContentLint`, and similar migration guards should be temporary or replaced with behavior. Comments, formatting, and unrelated identifiers should not determine test results.

### 8.4 Consolidation opportunities

- **`TestActs` / `TestEffects`:** keep resolver mechanics and effect semantics separate; centralize repeated production item/Move payload execution instead of checking the same payloads in both.
- **`TestCharacterSheet` / `TestCharacterTab` / `TestMoveGrantFlow`:** centralize tooltip/art presentation checks. Retain `TestMoveGrantFlow`'s unique Journal → Party → Shootout wiring.
- **Vendor suites:** retain distinct schema, content, stock-generation, transaction, navigation, and UI behavior, but remove repeated production price/offer assertions and share catalog fixtures.
- **`TestEventCatalog` / `TestLocationEventPlanner`:** avoid rerunning the same full catalog validation; keep planner-specific candidate, capability, and deterministic-selection tests.
- **`TestEncounterFlow` and `TestActorAnimations`:** table-drive repeated Zone cases. This removes copied code, not legitimate per-Zone coverage.
- **Shared harness:** extract common real-input helpers, isolated save storage, inventory-full fixtures, condition/deadline waits, and baseline read/update utilities.

### 8.5 Integration coverage that needs honest scoping

Several tests use real scenes but bypass the behavior named by their scenario. Directly forcing `battleOver`, fabricating victory, calling private continue handlers, teleporting to interactables, setting `playerNearby`, or advancing cutscenes directly can be valid setup for a focused routing test. It is not proof of real combat completion, proximity interaction, cutscene timing, or player input.

Examples include `TestPrologueFlow`, `TestBankRobberyFlow`, and parts of `TestNewGameReset`. Keep fast deterministic setup, but name the tested seam accurately and add a small number of true end-to-end smoke tests for the critical paths that remain unproven.

### 8.6 Timing, isolation, and diagnostics

- Real-time waits occur across animation, audio, Herb Picking, Shootout, Supply HUD, and flow tests. Prefer signals/condition waits and explicit deadlines; reserve elapsed-time bounds for actual timing contracts.
- Blocking CLI children in `TestOverworldMapCli` need their own timeout so a generator hang cannot stall the suite.
- Unguarded `[0]` and dictionary access after broad checks should be replaced with prerequisite assertions and early returns.
- Tests should clean up global RNG, `Engine.time_scale`, seed overrides, autoload configuration, generated files, and active save paths even after failure.
- Do not use fixed real-user slot names as disposable test fixtures.

## 9. Strengths to preserve

The review did not find a suite that should be broadly reduced to simple smoke tests. These are particularly valuable patterns:

- `TestActorShadow`: geometry derived from constants and synthetic art rather than copied production snapshots.
- `TestBeltOwnership`, `TestInventory`, and the stronger Party/vendor tests: ownership, reservations, atomicity, and idempotent commits.
- `TestTargeting`: movement, occupancy, squeeze, side, and boundary behavior.
- `TestAnimationSequencer`, `TestShootoutFocus`, and `TestShootoutTurnTiming`: soft-lock and lifecycle risks that pure rules cannot catch.
- `TestEffects` core sections: status stacking, expiry, source death, cleansing, and modifier order.
- `TestEncounterFlow` and `TestLocationEventFlow`: real routing, popup acknowledgement, return cleanup, and real-input examples.
- `TestSaveRestart` and the child verifiers: genuine fresh-process restoration rather than export/import in one process.
- `TestGeneratedLocationExploration`, `TestGeneratedLocationFlow`, and `TestGeneratedLocationSession`: seeded traversal, transitions, migration, depletion, and recovery.
- `TestChunkGeometry`, `TestChunkPostProcessor`, and `TestOverworldMapGeneration`: deterministic geometry/generation with strong edge cases.
- `TestEventPopup`, `TestOverworldMapTab`, and `TestJournal`: feasible patterns for real headless keyboard, mouse, and controller interaction.
- `TestPokerPresentation`, `TestShootoutUI`, and `TestSupplyHUD`: useful Control geometry, state, and layout checks despite their more brittle details.

## 10. Remediation status and recommended order

**Status (2026-12-31):** Phases 0-6 of the [improvement plan](Iterative/Test%20Suite%20Improvement%20Plan.md) have been implemented. Storage isolation, fail-closed baselines, mechanics/content separation, consolidation, real-input UI coverage, bounded waits/processes, and the parallel runner are in place. Two Phase 1 checks remain explicitly deferred: synthetic generator input fixtures for `TestOverworldMapCli`, and a true overflowing Supply HUD fixture for focus-driven scrolling. The clean unfiltered run executed 132 tests in 301.6s with 4 workers: 116 passed and 16 existing content/fixture/defect suites remain tracked in [Issues](../Issues.md) and [Testing](Testing.md).

The original remediation order was:

1. **Make the suite safe and executable:** fix the parse error and isolate all persistent storage before a full run.
2. **Remove false confidence:** repair dead/permissive assertions, fail setup prerequisites immediately, guard dependent accesses, and replace the test-local persistence coordinator.
3. **Make baselines deliberate:** missing fixtures fail verification; updates require an explicit reviewed action.
4. **Separate mechanics from production characterization:** retain strong behavior tests while centralizing exact balance/content snapshots.
5. **Build the shared harness:** isolated files, controlled RNG/time, semantic UI lookup, real-input helpers, condition waits, and full-state atomicity assertions.
6. **Consolidate by failure signal:** table-drive repeated cases and move unique assertions to the cheapest sufficient layer without deleting integration coverage.
7. **Add targeted missing evidence:** real critical-path UI smoke tests, selected visual goldens, and true player-path integration where current tests only force internal outcomes.

## 11. Definition of done for test changes

A test addition or refactor is complete when:

- Its purpose and category are clear from its name and assertions.
- The expected result is independent of the implementation being tested.
- The test fails for the intended regression, not only for incidental content or formatting changes.
- Setup failures and missing fixtures fail closed with actionable diagnostics.
- It uses controlled RNG/time and test-owned files, and it leaves no global or user-data side effects.
- UI claims distinguish direct handler coverage from real input and rendered visual coverage.
- Characterization changes are explicitly reviewed rather than automatically recorded.
- Focused affected suites pass, followed by the unfiltered `RunAll` merge gate when the change is ready.
- Any changed invocation, ownership, or testing workflow is reflected in [Testing](Testing.md); product defects and run results remain in their appropriate documents rather than being added to this baseline.
