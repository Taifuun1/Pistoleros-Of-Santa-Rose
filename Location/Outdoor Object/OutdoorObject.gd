@tool
extends StaticBody2D
class_name OutdoorObject

## About one 24x12 isometric tile.
const COLLISION_RADIUS := 8.0

@export var texture: Texture2D:
	set(value):
		texture = value
		_refresh.call_deferred()

## Offsets the sprite from the node origin. Use negative Y for tall props so the
## node origin can sit at the object's base for y-sorting.
@export var spriteOffset: Vector2 = Vector2.ZERO:
	set(value):
		spriteOffset = value
		_refresh.call_deferred()

## Flips the sprite horizontally.
@export var flipTexture: bool = false:
	set(value):
		flipTexture = value
		_refresh.call_deferred()

## Enables or disables the circular footprint.
@export var hitboxEnabled: bool = true:
	set(value):
		hitboxEnabled = value
		_refresh.call_deferred()

## Radius of the circular footprint.
@export var collisionRadius: float = COLLISION_RADIUS:
	set(value):
		collisionRadius = value
		_refresh.call_deferred()

## Footprint center relative to the node origin, independent of the sprite.
@export var collisionOffset: Vector2 = Vector2.ZERO:
	set(value):
		collisionOffset = value
		_refresh.call_deferred()


func _ready() -> void:
	_ensureChildren()
	_refresh()


## Builds the scene structure when the class is added directly from Create New Node.
func _ensureChildren() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		_addChild(sprite)
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		collision = CollisionShape2D.new()
		collision.name = "CollisionShape2D"
		_addChild(collision)
	if collision.shape == null:
		var circle := CircleShape2D.new()
		circle.resource_local_to_scene = true
		circle.radius = COLLISION_RADIUS
		collision.shape = circle


func _addChild(child: Node) -> void:
	add_child(child)
	if Engine.is_editor_hint():
		var sceneOwner := owner if owner != null else get_tree().edited_scene_root
		if sceneOwner != null:
			child.owner = sceneOwner


func _refresh() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		return
	if texture != null and sprite.texture != texture:
		sprite.texture = texture
	if sprite.offset != spriteOffset:
		sprite.offset = spriteOffset
	if sprite.flip_h != flipTexture:
		sprite.flip_h = flipTexture
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision == null:
		return
	var circle := collision.shape as CircleShape2D
	if circle != null and !is_equal_approx(circle.radius, collisionRadius):
		if !circle.resource_local_to_scene:
			circle = circle.duplicate() as CircleShape2D
			circle.resource_local_to_scene = true
			collision.shape = circle
		circle.radius = collisionRadius
	if collision.position != collisionOffset:
		collision.position = collisionOffset
	var shouldDisable := !hitboxEnabled
	if collision.disabled != shouldDisable:
		collision.disabled = shouldDisable
