# Location buildings

`Location/House/House.tscn` is the reusable isometric building node. Its script
(`House.gd`) owns the sprite texture and keeps the collision footprint aligned
with the visible building.

## Exports

| Export | Type | Purpose |
|---|---|---|
| `texture` | `Texture2D` | Building art. Setting it updates the `Sprite2D` immediately, including in the editor. |
| `flipTexture` | `bool` | Mirrors the sprite horizontally. The collision footprint follows. |

If `texture` is left empty, the `Sprite2D` texture authored in the scene is used
and the export is not overwritten.

## Inverted art

Textures whose filename contains `Inverted` (for example
`GeneralStoreWithoutTextYellowInverted.png`) are already mirrored. They must
not be flipped again just to face left.

The collision footprint is mirrored when:

```text
flipTexture XOR texture name contains "Inverted"
```

| Texture | `flipTexture` | Sprite `flip_h` | Collision mirrored | Footprint center (template) |
|---|---|---|---|---|
| normal | `false` | `false` | no | `0` |
| normal | `true` | `true` | yes | `36` |
| `...Inverted` | `false` | `false` | yes | `36` |
| `...Inverted` | `true` | `true` | no | `0` |

## Collision geometry

The base footprint is the authored `CollisionPolygon2D` diamond in
`House.tscn`:

```text
position = (0, 0)
polygon  = (0,37), (-72,1), (0,-35), (72,1)
```

`House.tscn` uses `Sprite2D.offset = (18, -21)`, matching the other building
sprites in the project. That puts the unflipped footprint over the building
mass; flipped and inverted art is mirrored to the opposite side.

Mirroring is performed about the sprite's visual center
(`Sprite2D.get_rect().get_center().x`), not the node origin. This keeps the
footprint correct if the sprite offset changes, and matches the hand-authored
offsets in `Lazysprings.tscn` (unflipped footprints at `x = 0`, flipped or
inverted footprints at `x = 36` for that scene's `offset = (18, -21)`).

The script only writes node properties when they differ, so opening a scene in
the editor does not dirty it unnecessarily.
