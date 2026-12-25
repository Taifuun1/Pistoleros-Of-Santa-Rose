# Interior layering and `InteriorFixture`

## Creating a new room

**Start from `Location/Vendors/Interiors/Template/InteriorTemplate.tscn`** (duplicate it into your room's folder and rename). It already has the right skeleton, one example of each mount type, and a safe spawn/exit pair. `Location/Vendors/Interiors/Template/InteriorTemplatePreview.tscn` is the same interior plus a player for F6 inspection; `Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn` is the full example with every mount type. `Tools/BuildInteriorTemplate.gd` regenerates both files and preserves their UIDs.

Keep this structure (it is what makes everything sort together):

```
<Room> (Node2D, y_sort_enabled = true)
├─ TileMapLayer   (floor, LocationTileset.tres, z_index = -1, y_sort_enabled)
├─ TileMapLayer2  (objects: walls, counters, displays, door; y_sort_enabled)
├─ TileMapLayer3  (fixtures: racks, wall shelves, gun racks; y_sort_enabled)
├─ Props          (Node2D, y_sort_enabled = true)
│  └─ InteriorFixture per mounted group (+ Sprite2D children)
├─ VendorActor    (optional shopkeeper)
├─ PlayerSpawn    (Marker2D, walkable floor cell, off the activation diamonds)
├─ ExitMarker     (Marker2D, at the door tile)
└─ SortOverlay    (optional F1 inspection overlay)
```

### 1. Lay the tiles

- **Floor** (`LocationTileset.tres`, `Floors.png` atlas `(4,0)`) on the floor layer only. Floors never occlude anything (`z_index = -1`).
- **Walls** (`LocationObjects.tres`, `Walls.png`): back diagonals use atlas `(1,1)` / `(2,1)` (y_sort_origin 0), front diagonals `(1,0)` / `(2,0)` (y_sort_origin 5), corners and the door as in the template. `Doors.png` uses y_sort_origin 6.
- **Counters / displays** (`Counter*.png`, `StoreDisplay*.png`): y_sort_origin 6, and their collision polygon blocks the floor diamond *in front* of the cell, so leave the front row free for the player.
- **Racks / shelves / gun racks** (`ClothRack.png`, `Shelves.png`, `GunRack*.png`) on `TileMapLayer3`. ClothRack art is 24x48 drawn above its cell, `Shelves.png` has `texture_origin = (0,18)`, `GunRack.png` `(0,12)`.
- Do **not** change tile `y_sort_origin` or `texture_origin` per room: they live in the shared tileset and define the tile's sort key for every room. Tile keys come out of the tile, never out of where you dropped it.

### 2. Mount props with `InteriorFixture`

One fixture per group under `Props`. Never a free-floating Sprite2D whose position is "art centre plus a constant".

| Prop type | Settings |
|---|---|
| Wall/rack mounted (rifles, pistols, shelf packs) | `autoSupport = true` — the front-most tile art the group overlaps becomes the support |
| Shelf boots / items on a display | explicit `supportLayer`/`supportCell`, `behindSupport = false` |
| Clothes on a rack | explicit support = the rack cell, `behindSupport = true` (anchor = rack key − 1, so the bars cross in front) |
| Floor props (sacks, pots) | support = the floor cell they stand on (`TileMapLayer`), anchor = that floor row |

Children are Sprite2D with `offset = (0,0)`; their local position is the art offset from the anchor. `applySupport()` recomputes the key and compensates child Y, so **re-anchoring never moves the art**, and it also mirrors the support into metadata for audits. `supportStatus` must read `ok`.

### 3. Vendor, spawn and exit

- Put the shopkeeper behind the counter and use `flipSprite` / `interactionOffset` so the activation tile sits across the counter, not on the vendor.
- `ExitMarker` goes on the door tile. `PlayerSpawn` goes on a **walkable floor cell outside both activation diamonds** (24x12 plus the player radius), ideally 20–70 px from the exit. Never `PlayerSpawn == ExitMarker`.
- The exit diamond is also the vendor's activation diamond, so check both.

### 4. Preview

Duplicate `InteriorTemplatePreview.tscn` alongside your room (interior instance + `PlayerActor` at your spawn), or instance your interior in a `VendorRoom` through the normal door flow. **F6** to walk around, **F1** to cycle the overlay (off → sort keys/anchors → +collision/walkable). Walk in front of and behind every fixture: mounted props must draw over their backing and behind you when you stand in front of it.

### 5. Validate

- Add your room to `ROOMS` in `Tools/InteriorLayeringFix.gd` with `"mode": "explicit", "explicit": [], "markers": false` to audit without touching it, then run `godot --headless --script res://Tools/InteriorLayeringFix.gd -- --audit` and drive `clipping_samples` to **0**. The report includes `fixtures` and `sprites` so an empty room cannot masquerade as a pass; `fixture_errors` must also be empty. Both direct `Props/Sprite2D` mounts and `InteriorFixture` groups are checked.
- Run `Tests/TestVendorNavigation.gd` for vendor rooms (spawn/exit and door round-trips) and `Tests/TestInteriorFixture.gd` for the mount rules.
- Programmatic saves must carry a `uid="uid://..."` header (Quick Open): `Tools/AssignResourceUids.gd` assigns missing ones. A duplicated scene should get a *new* UID, not the template's.
- To make the room enterable, register it in `Data/Vendors/VendorCatalog.gd` (`roomScene`) and place its `VendorDoor` in the town scene.

---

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
