# New room starting point

- `InteriorTemplate.tscn` — duplicate this into your room's folder and rename.
  It has the correct y-sorted skeleton (floor at z = -1, object layers, `Props`),
  a `ClothRack`, one mounted example per prop type, a vendor actor, and
  `PlayerSpawn` / `ExitMarker` markers (which may share one tile). It contains
  no debugging overlay.
- `InteriorTemplatePreview.tscn` — the same interior plus a player and the
  preview-owned `SortOverlay`. Press **F6** to walk around and **F1** to cycle
  the sort-key / collision / walkable overlay.

Full workflow: `Docs/System Design/Interior Layering.md` ("Creating a new room").
Mount rules: `Location/Entities/Interior/InteriorFixture.gd` (support cell,
`behindSupport`, `autoSupport`, `applySupport()` which preserves art).
Audit: add your room to `ROOMS` in `Tools/InteriorLayeringFix.gd` and run
`godot --headless --script res://Tools/InteriorLayeringFix.gd -- --audit`.
Regenerate both scenes: `godot --headless --script res://Tools/BuildInteriorTemplate.gd`.
