extends SceneTree

## Headless validation for the House texture/flip setup (Location/House/House.gd):
## the exported texture updates the sprite, and the collision footprint mirrors
## for flipped sprites and for textures whose name says they are inverted.
## Run with: godot --headless --script res://Tests/TestHouse.gd

const HOUSE_SCENE := preload("res://Location/House/House.tscn")
const NORMAL_TEXTURE := "res://Assets/Buildings/HouseYellow.png"
const INVERTED_TEXTURE := "res://Assets/Buildings/GeneralStoreWithoutTextYellowInverted.png"

var failures = 0
var checks = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var house = HOUSE_SCENE.instantiate()
	root.add_child(house)

	var sprite := house.get_node("Sprite2D") as Sprite2D
	var collision := house.get_node("CollisionPolygon2D") as CollisionPolygon2D
	var normal: Texture2D = load(NORMAL_TEXTURE)
	var inverted: Texture2D = load(INVERTED_TEXTURE)

	house.texture = normal
	house.flipTexture = false
	house._refresh()
	_check(sprite.texture == normal, "the exported texture reaches the sprite")
	_check(is_equal_approx(_centerX(collision), 0.0), "normal, unflipped keeps the authored footprint")

	house.flipTexture = true
	house._refresh()
	_check(sprite.flip_h, "the flip export mirrors the sprite")
	_check(is_equal_approx(_centerX(collision), 36.0), "normal, flipped mirrors the footprint")

	house.texture = inverted
	house.flipTexture = false
	house._refresh()
	_check(!sprite.flip_h, "an inverted texture is not flipped again")
	_check(is_equal_approx(_centerX(collision), 36.0), "inverted, unflipped mirrors the footprint")

	house.flipTexture = true
	house._refresh()
	_check(sprite.flip_h, "flipping an inverted texture mirrors the sprite")
	_check(is_equal_approx(_centerX(collision), 0.0), "inverted, flipped returns the authored footprint")

	house.queue_free()

	print("\nTestHouse: %d passed, %d failed" % [checks - failures, failures])
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _centerX(collision: CollisionPolygon2D) -> float:
	var sum := 0.0
	for point in collision.polygon:
		sum += point.x
	return collision.position.x + sum / maxf(1.0, float(collision.polygon.size()))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		print("FAIL: %s" % label)
