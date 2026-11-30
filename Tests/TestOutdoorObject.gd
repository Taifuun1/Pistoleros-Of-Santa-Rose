extends SceneTree

## Headless validation for the Outdoor Object texture/flip setup
## (Location/Outdoor Object/OutdoorObject.gd): the exported texture reaches the
## sprite, spriteOffset lifts tall art, flipTexture mirrors it with no
## inverted-name special case, the collision offset/radius are configurable per
## instance, and hitboxEnabled toggles the footprint.
## Run with: godot --headless --script res://Tests/TestOutdoorObject.gd

const OUTDOOR_OBJECT_SCENE := preload("res://Location/Outdoor Object/OutdoorObject.tscn")
const OUTDOOR_OBJECT_UID := "uid://blynfecfo4ycm"
const NORMAL_TEXTURE := "res://Assets/Outdoor Objects/Boulder.png"
const INVERTED_TEXTURE := "res://Assets/Buildings/GeneralStoreWithoutTextYellowInverted.png"

var failures = 0
var checks = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var object = OUTDOOR_OBJECT_SCENE.instantiate()
	root.add_child(object)

	var sprite := object.get_node("Sprite2D") as Sprite2D
	var collision := object.get_node("CollisionShape2D") as CollisionShape2D
	var normal: Texture2D = load(NORMAL_TEXTURE)
	var inverted: Texture2D = load(INVERTED_TEXTURE)
	var shape := collision.shape as CircleShape2D

	_check(ResourceLoader.get_resource_uid("res://Location/Outdoor Object/OutdoorObject.tscn") != ResourceUID.INVALID_ID, "the scene has a resource UID")
	_check(load(OUTDOOR_OBJECT_UID) == OUTDOOR_OBJECT_SCENE, "the scene loads through its resource UID")
	_check(FileAccess.file_exists("res://Location/Outdoor Object/OutdoorObject.tscn"), "the scene file is visible to the resource system")

	object.texture = normal
	object.flipTexture = false
	object._refresh()
	_check(sprite.texture == normal, "the exported texture reaches the sprite")
	_check(object.get_node_or_null("Sprite2D") == sprite, "the scene has a single sprite")
	_check(object.get_node_or_null("CollisionShape2D") == collision, "the scene has a single collision shape")
	_check(!sprite.flip_h, "the sprite starts unflipped")
	_check(sprite.offset.is_equal_approx(object.spriteOffset), "the sprite uses the sprite offset")
	_check(collision.position.is_equal_approx(Vector2.ZERO), "the default footprint sits at the node origin")
	_check(!collision.disabled, "the hitbox is enabled by default")
	_check(shape != null, "the footprint is round")
	_check(is_equal_approx(shape.radius, 8.0), "the footprint starts at the authored radius")

	object.collisionRadius = 12.0
	object._refresh()
	_check(is_equal_approx((collision.shape as CircleShape2D).radius, 12.0), "the collision radius is configurable")
	object.collisionRadius = 8.0
	object._refresh()
	_check(is_equal_approx((collision.shape as CircleShape2D).radius, 8.0), "the collision radius can be restored")

	var secondObject = OUTDOOR_OBJECT_SCENE.instantiate()
	root.add_child(secondObject)
	var secondCollision := secondObject.get_node("CollisionShape2D") as CollisionShape2D
	object.collisionRadius = 10.0
	object._refresh()
	_check(is_equal_approx((secondCollision.shape as CircleShape2D).radius, 8.0), "collision radius changes stay per instance")
	object.collisionRadius = 8.0
	object._refresh()
	secondObject.queue_free()

	object.collisionOffset = Vector2(0, -24)
	object._refresh()
	_check(collision.position.is_equal_approx(Vector2(0, -24)), "the collision offset positions the footprint independently")
	object.collisionOffset = Vector2.ZERO
	object._refresh()
	_check(collision.position.is_equal_approx(Vector2.ZERO), "the collision offset can be restored")

	object.spriteOffset = Vector2(0, -24)
	object._refresh()
	_check(sprite.offset.is_equal_approx(Vector2(0, -24)), "the sprite offset lifts tall art")
	object.spriteOffset = Vector2.ZERO
	object._refresh()
	_check(sprite.offset.is_equal_approx(Vector2.ZERO), "the sprite offset can be restored")

	object.hitboxEnabled = false
	object._refresh()
	_check(collision.disabled, "the hitbox can be turned off")
	object.hitboxEnabled = true
	object._refresh()
	_check(!collision.disabled, "the hitbox can be turned back on")

	object.flipTexture = true
	object._refresh()
	_check(sprite.flip_h, "the flip export mirrors the sprite")

	object.texture = inverted
	object.flipTexture = false
	object._refresh()
	_check(!sprite.flip_h, "inverted names are not special-cased")
	_check(sprite.offset.is_equal_approx(object.spriteOffset), "texture changes leave the sprite offset alone")
	_check(collision.position.is_equal_approx(Vector2.ZERO), "texture changes leave the collision offset alone")
	_check(is_equal_approx((collision.shape as CircleShape2D).radius, 8.0), "texture changes leave the round footprint alone")

	var fromClass = load("res://Location/Outdoor Object/OutdoorObject.gd").new()
	root.add_child(fromClass)
	var classSprite := fromClass.get_node_or_null("Sprite2D") as Sprite2D
	_check(classSprite is Sprite2D, "the class creates its sprite when added as a node")
	var classCollision := fromClass.get_node_or_null("CollisionShape2D") as CollisionShape2D
	_check(classCollision != null, "the class creates its collision shape when added as a node")
	_check(classSprite != null and classSprite.offset.is_equal_approx(fromClass.spriteOffset), "the class-created sprite uses the sprite offset")
	_check(classCollision != null and classCollision.shape is CircleShape2D and is_equal_approx((classCollision.shape as CircleShape2D).radius, 8.0), "the class-created footprint starts at the default radius")
	_check(classCollision != null and classCollision.position.is_equal_approx(Vector2.ZERO), "the class-created footprint starts at the node origin")
	_check(classCollision != null and !classCollision.disabled, "the class-created hitbox starts enabled")
	fromClass.queue_free()

	object.queue_free()

	print("\nTestOutdoorObject: %d passed, %d failed" % [checks - failures, failures])
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s" % label)
