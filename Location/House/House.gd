@tool
extends StaticBody2D

## Footprint of the unflipped, non-inverted texture in local space.
const BASE_COLLISION_POSITION := Vector2.ZERO
const BASE_COLLISION_POLYGON: Array[Vector2] = [
	Vector2(0, 37),
	Vector2(-72, 1),
	Vector2(0, -35),
	Vector2(72, 1),
]

@export var texture: Texture2D:
	set(value):
		texture = value
		_refresh.call_deferred()

## Flips the sprite horizontally; the collision footprint follows.
@export var flipTexture: bool = false:
	set(value):
		flipTexture = value
		_refresh.call_deferred()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		return
	if texture != null and sprite.texture != texture:
		sprite.texture = texture
	if sprite.flip_h != flipTexture:
		sprite.flip_h = flipTexture
	var collision := get_node_or_null("CollisionPolygon2D") as CollisionPolygon2D
	if collision != null:
		_applyCollision(collision, sprite)


func _applyCollision(collision: CollisionPolygon2D, sprite: Sprite2D) -> void:
	var resolvedTexture: Texture2D = texture if texture != null else sprite.texture
	var mirrored := flipTexture != _isInverted(resolvedTexture, sprite)
	var pivotX := sprite.position.x + sprite.get_rect().get_center().x
	var points := PackedVector2Array()
	for point: Vector2 in BASE_COLLISION_POLYGON:
		var absolute: Vector2 = BASE_COLLISION_POSITION + point
		if mirrored:
			absolute.x = 2.0 * pivotX - absolute.x
		points.append(absolute - BASE_COLLISION_POSITION)
	if collision.position != BASE_COLLISION_POSITION:
		collision.position = BASE_COLLISION_POSITION
	if collision.polygon != points:
		collision.polygon = points


func _isInverted(resolvedTexture: Texture2D, sprite: Sprite2D) -> bool:
	var sourceName := ""
	if resolvedTexture != null:
		sourceName = resolvedTexture.resource_path.get_file()
		if sourceName.is_empty():
			sourceName = resolvedTexture.resource_name
	return sourceName.to_lower().contains("inverted") \
		or sprite.name.to_lower().contains("inverted")
