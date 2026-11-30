# Location outdoor objects

`Location/Outdoor Object/OutdoorObject.tscn` is the reusable isometric prop node
for trees, bushes, rocks, fences and similar scenery. Its script
(`OutdoorObject.gd`) owns the sprite texture and exposes an independently
positioned circular footprint.

## Using it in the editor

`OutdoorObject` is a global class, so it is available in the **Create New Node**
dialog (Ctrl+A). When added that way the script creates the `Sprite2D` and
`CollisionShape2D` children itself.

The complete scene is also available through **Instantiate Child Scene**
(Ctrl+Shift+A) or by dragging `OutdoorObject.tscn` into the scene tree. Use this
route when you want the authored scene structure with no script-side setup.

Godot 4.4+ presents Instantiate Child Scene as a quick-open list. The empty
list can show only recently used scenes, so type `Outdoor` in the search field
instead of browsing the initial list. The command adds a child to the currently
open scene, so open the destination scene first.

If the editor does not list the new folder, class or scene yet, reload the
project (`Project > Reload Current Project`) or restart the editor so the
filesystem, resource UID and global class caches are rescanned.

## Exports

| Export | Type | Purpose |
|---|---|---|
| `texture` | `Texture2D` | Prop art. Setting it updates the `Sprite2D` immediately, including in the editor. |
| `spriteOffset` | `Vector2` | Offsets the sprite from the node origin. Use negative Y for tall props. |
| `flipTexture` | `bool` | Mirrors the sprite horizontally. |
| `hitboxEnabled` | `bool` | Enables or disables the `CollisionShape2D`. Defaults to on. |
| `collisionRadius` | `float` | Radius of the circular footprint. Defaults to `8`. |
| `collisionOffset` | `Vector2` | Footprint center relative to the node origin, independent of the sprite. Defaults to zero. |

If `texture` is left empty, the `Sprite2D` texture authored in the scene is used
and the export is not overwritten.

Unlike `House`, texture names are not inspected: an `Inverted` filename has no
special meaning here, and `flipTexture` is the only thing that mirrors the
sprite.

## Sprite and collision

`spriteOffset` is applied to `Sprite2D.offset`. It defaults to zero, which
centers the art on the node.

The `CollisionShape2D` is independent of the sprite, matching the split used by
`DynamicSprite` (`collisionPosition` / `collisionSize`):

- `collisionOffset` places the circle relative to the node origin.
- `collisionRadius` sizes the circle.
- The default `(0, 0)` / `8` footprint sits at the node origin, which is also
  the middle of a centered sprite.

For tall scenery, put the node at the ground/base position, lift the art with
`spriteOffset.y`, and keep the collision at the trunk/base. The migrated Birch
instances use:

```text
spriteOffset = (0, -40)
collisionOffset = (2, 0)      # (-2, 0) when flipped
collisionRadius = 6
```

The negative sprite offset moves the texture up without moving the node origin,
so the root stays at the trunk base for y-sorting while the visual and hitbox
stay where they were before. The hitbox does not follow the sprite's visual
center, so it stays out of the canopy.

The circle shape is marked `resource_local_to_scene`, so changing
`collisionRadius` on one instance does not mutate the shape used by other
instances.

`hitboxEnabled` drives `CollisionShape2D.disabled`. Turn it off for purely
decorative props that the player should walk through; toggle it in the
Inspector and the editor updates immediately.

## Y-sorting

Outdoor props are sorted with the actors, so each location's `OutdoorObjects`
container must have **Y Sort Enabled** on. `Entities` is already y-sorted; if
`OutdoorObjects` is not, its entire subtree is drawn as one group at the
container's origin and always appears behind the actor.

The sort key is the `OutdoorObject` node's origin, not the sprite's visible
center. For tall props, align the node origin with the visual base:

- put the node at the ground/base position,
- set `spriteOffset.y` to lift the art by the base-to-center distance,
- keep `collisionOffset` near the base.

Otherwise a tall tree sorts by its center and can draw in front of an actor
standing behind its trunk.
