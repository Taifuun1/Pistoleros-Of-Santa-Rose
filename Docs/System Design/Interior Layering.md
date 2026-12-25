# Interior layering and `InteriorFixture`

Vendor interiors draw floors, object tiles, mounted props and actors in one
flattened Y-sort list (the room root, `Props` and `VendorRoom`/`Room` are all
`y_sort_enabled`). Clipping bugs come from placing art without recording the sort
key it belongs to, so every mounted prop group uses one reusable fixture node.

## Sort keys

| Item | Sort key |
|---|---|
| Tile | `map_to_local(cell).y + TileData.y_sort_origin + layer.y_sort_origin` |
| `InteriorFixture` | its `position.y` |
| Actor | its `position.y` (feet) |

Higher keys draw later (in front). Ties resolve by scene-tree order: `Props`
comes after the tile layers, so a fixture sitting **exactly** on its support key
draws over that tile, and a fixture one pixel below it draws behind it.
`TileMapLayer.y_sort_origin` is `0` in the interiors; the object tiles' own
`y_sort_origin` lives in `Tilesets/LocationObjects.tres` and is the single source
of tile keys.

## `Location/Entities/Interior/InteriorFixture.gd`

A plain `Node2D` under a y-sorted `Props` container. It is **not** y-sorted
itself, so the whole group sorts as one item at the fixture's `position.y`;
children draw in tree order within the group.

| Export | Meaning |
|---|---|
| `supportLayer` | Name of the `TileMapLayer` holding the support tile |
| `supportCell` | Cell of the support tile |
| `behindSupport` | `true` mounts at `key - 1` (behind the support art), `false` mounts at `key` (over it) |
| `autoSupport` | `true` recomputes the support as the front-most tile whose opaque pixels overlap the group's art |

`applySupport()` recomputes the key, mirrors the support into `supportLayer` /
`supportCell` / `behindSupport` **metadata** (the audit contract), and moves every
child sprite's local Y by the opposite delta, so **re-anchoring never moves the
art**. `supportStatus` reports `ok`, `no room`, `no layer`, `no tile` or
`no backing`. Setters re-apply deferred, so changing a value in the Inspector
re-anchors the fixture in the editor as well.

Use `autoSupport = true` for wall/rack mounted props (rifles, pistols, shelf
packs): the front-most overlapping tile is the backing the props must draw over.
Use an explicit support for props that must keep their own fixture even when
something stands in front of it — shelf boots (their rack is in front of them)
and rack clothes (mounted one pixel behind their own rack).

## Authoring a room

1. Lay the floor (`z_index = -1`), then walls/counters on `TileMapLayer2` and
   fixtures (racks, wall shelves) on `TileMapLayer3`.
2. Add an `InteriorFixture` per mounted group under `Props`, set its support
   (or `autoSupport`), and place the prop sprites under it. Sprite `offset`
   stays `(0, 0)`; the local position is the art offset from the anchor.
3. Re-apply `applySupport()` (or change any support export) after editing tiles.
4. Run the audit and a zoom render for the intentional overlaps (rack bars,
   shelf lips).

## Validation and lab

- `Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn` demonstrates every
  mount type with an F1 overlay (sort keys, anchors, collision, walkable floor).
- `Tools/BuildLayeringLab.gd` regenerates the lab and preserves its resource UID.
- `Tools/CheckLayeringLab.gd` asserts every fixture sits on its support key and
  samples walkable floor for props drawing over the player.
- `Tests/TestInteriorFixture.gd` covers explicit/behind/auto support, art
  preservation, invalid supports, and the lab integration.
- `Tools/AssignResourceUids.gd` assigns missing resource UIDs so new scenes show
  up in Quick Open.

## Applying the audit to existing rooms

`Tools/InteriorLayeringFix.gd` audits the Lazysprings vendor interiors and, with
`--write`, applies the fixes surgically (only `position.y` / `offset.y` change,
each property's own X is preserved):

```bash
godot --headless --script res://Tools/InteriorLayeringFix.gd -- --audit
godot --headless --script res://Tools/InteriorLayeringFix.gd            # plan
godot --headless --script res://Tools/InteriorLayeringFix.gd -- --write # apply
```

`--audit` reports props that draw over the player at walkable positions while
their support tile sorts behind the player. The fixer anchors those props, plus
props whose art is hidden by a tile in front of them, to the front-most tile art
they overlap (`+1` in the general store, which already used `display key + 1`).
`PlayerSpawn` is moved to the closest walkable floor cell that is clear of the
exit and vendor activation diamonds (24x12, plus the player's radius) when it
started inside one. No other nodes, properties or files are touched.
