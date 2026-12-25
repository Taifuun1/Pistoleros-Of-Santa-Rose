# Layering lab

A standalone test room for the interior layering workflow. It is **not** used by
any vendor, door or test: nothing in the existing rooms changed.

## Inspect it

1. Open `Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn` in the editor.
2. Press **F6** (run this scene). The room runs standalone: no SceneManager, no
   vendor menu, no autoload dependency beyond the normal player script.
3. Walk with **WASD / arrow keys**. The vendor behind the counter is decorative.
4. **F1** cycles the overlay: `0` off, `1` sort keys + fixture anchors,
   `2` same plus tile collision polygons and sampled walkable floor.

Overlay legend:

- magenta tick = the sort key of an object tile
  (`map_to_local(cell).y + TileData.y_sort_origin + layer.y_sort_origin`)
- magenta rect = the tile's art rect (art can sit far above its key)
- cyan cross = a fixture anchor (the group's sort key) with its name and key,
  linked to the art center of each prop it owns
- yellow polygon = tile collision footprint, green dots = walkable floor samples
- white rings = `PlayerSpawn` / `ExitMarker`

## What to check while walking

- Boots on the display shelves (`BootsShelfLeft/Mid/Back`) stay **behind** you
  when you stand in the aisle in front of those shelves, and stay on top of the
  shelf art. The back boots are partially hidden by the cloth rack in front of
  them, which is the intended occlusion.
- Jackets on the cloth racks hang **behind** the rack bars
  (`behindSupport = true`, anchor = rack key − 1). When you walk behind a rack,
  the rack and its clothes draw over you; when you stand in front, you win.
  `RackFrontDisplay` is the deliberate counter-example: one jacket mounted at
  the rack key, so it draws in front of the rack and of the other jackets.
- Rifles on the walls draw **over the front-most wall segment they overlap**
  (`WallRiflesA/B`, `WallRifleRight`), never behind the next wall segment, and
  they fall behind you as soon as you stand in front of that wall.
- Pistols on the gun racks, and the small items on the wall shelves, draw over
  their shelf/rack backing.
- Floor props (`FloorSack`, `FloorSalt`, `FloorPot`) stand on clear floor cells:
  they are not swallowed by walls or the door tile, and they sort against you by
  the floor row they stand on.
- Floors never cover anything (`z_index = -1`); walls, counters, barrels, the
  box and the door block movement through their tile collision polygons.

## The convention this demonstrates

Each prop group is an **`InteriorFixture`** (`Location/Entities/Interior/InteriorFixture.gd`,
a plain `Node2D`, not y-sorted itself) under `Props`, so one anchor = one sort item:

- `anchor.position.y` = the support tile's sort key, or **key − 1** to sit behind
  the support's art (ties go to `Props`, which comes after the tile layers).
- Art placement lives in the child sprites' local `position`, with
  `offset = (0,0)`. `applySupport()` compensates child Y by the opposite delta,
  so re-anchoring a fixture never moves the art.
- Every anchor exposes `supportLayer`, `supportCell` and `behindSupport` as
  Inspector exports **and** as metadata, plus `autoSupport` (front-most
  overlapping tile becomes the support) and `supportStatus`, so the rule is
  machine-checkable instead of tribal knowledge.

Mounted props use the front-most tile art they overlap as their backing; shelf
boots and rack clothes name their support explicitly, because a rack may stand
in front of their shelf and must not become their anchor.

## Rebuild / verify

```bash
# Regenerates LayeringLab.tscn from the spec (tile shell copied read-only from
# LazyspringsGunstore, props rebuilt from the tables in the script).
# The builder also re-inserts the scene's existing resource UID into the saved
# header, so the room stays visible in the editor's Quick Open (Ctrl+P).
godot --headless --script res://Tools/BuildLayeringLab.gd

# Checks anchors against their support tiles and samples every walkable floor
# point for props drawing over the player. Exits non-zero on any violation.
godot --headless --script res://Tools/CheckLayeringLab.gd
```

Resource UIDs: `ResourceSaver.save()` does not write a `uid="uid://..."` header,
and Godot's Quick Open / UID cache only lists resources that have one. After
saving programmatically, run `Tools/AssignResourceUids.gd` (report only) or with
`--write` to assign missing UIDs, then let the editor re-index (focus/restart
the editor, or `godot --headless --editor --path . --quit-after 600`).

Current status: 18 fixture anchors, 845 walkable samples, 0 anchor mismatches,
0 prop-over-player violations. The remaining tile-over-prop coverage reported
by the checker is intentional: rack bars over jackets, the rack in front of the
back boots, and one grazing pixel on each wall-rifle group.
