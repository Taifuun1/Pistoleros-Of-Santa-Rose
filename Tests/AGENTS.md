# Testing rules for LLM agents

Apply these rules to work in `Tests/`. Follow the [testing baseline](../Docs/System%20Design/Test%20Suite%20Review%20and%20Testing%20Baseline.md) for rationale and the [improvement plan](../Docs/System%20Design/Iterative/Test%20Suite%20Improvement%20Plan.md) for planned remediation. Use `Docs/System Design/Testing.md` for commands.

## Allowed testing scope

Tests must provide distinct evidence for one or more of:

1. **Rules:** formulas, state transitions, legality, boundaries, geometry, and invalid input.
2. **Coherence:** ownership, conservation, atomicity, idempotence, lifecycle, and scene routing between real collaborators.
3. **Persistence:** canonical snapshots, migration, rollback, slots, New Game reset, and fresh-process Continue.
4. **Interaction:** production UI state/layout and critical keyboard, mouse, or controller paths.
5. **Characterization:** explicitly approved production-balance, seeded-generation, or compatibility baselines.

Do not add tests solely for coverage, getters/setters, implementation shape, exact incidental content, or source-code substrings. Do not add broad end-to-end, screenshot, performance, or statistical suites unless the requested behavior requires them.

## Choose the smallest sufficient test

- Default to small synthetic unit fixtures with independently calculated expectations.
- Use domain tests for commands and unchanged-state guarantees.
- Use real scenes/autoloads only for wiring, routing, lifecycle, persistence, or UI behavior that cannot be proven below that seam.
- Use content validation for schemas, stable ids, references, reachability, and malformed-fixture teeth.
- Keep exact production stats, prices, counts, and seeded outcomes in explicitly named characterization coverage, not unrelated mechanics tests.
- Reuse existing helpers and table-drive repeated cases. Do not introduce a new test framework.

## Required test quality

- Each test needs a named behavior and a distinct failure signal.
- Never compute expectations by calling the implementation under test.
- Assert boundary values and specific failure reasons where callers depend on them.
- For refusal/atomicity, compare the full relevant before/after state, including counters and signals.
- Control RNG directly for branch tests; use seeded statistical checks sparingly.
- Do not use `_check(true)`, permissive `or` escape hatches, silently skipped checks, or `child_count > 0` as proof of a specific view.
- Guard array/dictionary access after failed prerequisites; fail setup immediately with useful context.
- Avoid private fields/methods unless they are the explicit unit under test.
- Do not change production behavior or rebalance content merely to preserve an incidental test expectation.

## UI limits

- Test production Controls, visibility, enabled state, semantic text, focus, containment, non-overlap, and overflow.
- Use `Input.parse_input_event()` for each major modal's primary and close/cancel path; direct signals are acceptable for lower-level component logic.
- Verify disabled/background input rejection and focus restoration for modals.
- Prefer semantic lookup/stable test ids over deep node paths and repeated exact cosmetic copy.
- Headless layout assertions do not prove rendering. Add visual goldens only when explicitly requested.

## Isolation and baselines

- Use test-owned temporary roots for every save, slot, settings, log, preview, or generated file.
- Never delete or overwrite `user://savegame.json`, `user://saves`, or other developer data.
- Restore `Engine.time_scale`, RNG, autoload configuration, seed overrides, and save paths during cleanup.
- Ordinary test runs must never create or update committed baselines. Missing/malformed baselines fail closed; update them only through explicit `--update-baseline` maintenance runs and review the diff.
- Prefer condition/signal waits with deadlines over sleeps or fixed frame counts.

## Before deleting or merging coverage

State which unique regression loses coverage. Shared fixtures or similar assertions are not sufficient reason to delete a test. Preserve distinct resolver, domain, persistence, scene-routing, and input failure signals; move unique cases to the cheapest sufficient suite instead.

## Completion

- Make the minimum changes required for the behavior under test.
- Run affected focused suites first; run unfiltered `RunAll` before completing shared or multi-suite changes.
- Do not run destructive persistence suites until their isolated storage is configured and asserted.
- Report actual commands/results, remaining gaps, and any baseline updates. Do not claim coverage from test names alone.
