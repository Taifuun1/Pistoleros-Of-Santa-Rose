extends Node

## Focused validation of LocationInteractionDirector suspension
## (Docs/System Design/Iterative/Generated Location Polish.md §18).

const DirectorScene = preload("res://Nodes/Interaction/LocationInteractionDirector.tscn")
const InteractableScript = preload("res://Nodes/Interaction/LocationInteractable.gd")

var failures := 0


func _ready() -> void:
	await _run()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	print("--- Director suspension suspends selection and interaction ---")
	var host := Node2D.new()
	add_child(host)
	var director = DirectorScene.instantiate()
	host.add_child(director)
	var player := CharacterBody2D.new()
	player.add_to_group("location_player")
	player.collision_layer = 2
	player.collision_mask = 0
	var playerShape := CollisionShape2D.new()
	var playerCircle := CircleShape2D.new()
	playerCircle.radius = 2.0
	playerShape.shape = playerCircle
	player.add_child(playerShape)
	host.add_child(player)
	var target = _makeTarget(host, Vector2(12, 0), "Near")
	var count := [0]
	target.activated.connect(func(_target): count[0] += 1)

	await _physicsFrames(5)
	_check(director.getBestTarget() == target, "the director selects the nearby target")
	var icon: Node2D = director.iconAnchor
	_check(icon != null and icon.visible, "a selected target shows the interact icon")
	_check(icon != null and icon.global_position.x == player.global_position.x and icon.global_position.y < player.global_position.y, "the interact icon floats above the player")
	var floating = icon.get_node_or_null("InteractIcon") if icon != null else null
	_check(floating != null and floating.icon != null and floating.icon.resource_path.ends_with("Assets/Icons/Interact.png"), "the interact icon uses Assets/Icons/Interact.png")
	var bobMoved := false
	var deadline := Time.get_ticks_msec() + 1200
	while floating != null and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if absf(floating.position.y) > 0.05:
			bobMoved = true
			break
	_check(bobMoved, "the interact icon bobs up and down")

	var iconOffset: Vector2 = icon.global_position - player.global_position
	player.global_position = Vector2(18, 4)
	await _physicsFrames(2)
	_check(icon != null and (icon.global_position - player.global_position).is_equal_approx(iconOffset), "the interact icon follows the player")

	director.setSuspended(true)
	await _physicsFrames(3)
	_check(director.getBestTarget() == null, "suspension clears the current target")
	_check(icon != null and !icon.visible, "suspension hides the interact icon")
	director._unhandled_input(_actionEvent("INTERACT"))
	_check(count[0] == 0, "suspended INTERACT activates nothing")

	director.setSuspended(false)
	await _physicsFrames(3)
	_check(director.getBestTarget() == target, "resuming selects a fresh target")
	_check(icon != null and icon.visible, "resuming restores the interact icon")
	director._unhandled_input(_actionEvent("INTERACT"))
	_check(count[0] == 1, "INTERACT works again after resume")
	host.queue_free()
	await get_tree().process_frame


func _physicsFrames(count: int) -> void:
	for _index in count:
		await get_tree().physics_frame


func _makeTarget(host: Node2D, position: Vector2, prompt: String) -> Area2D:
	var target := Area2D.new()
	target.set_script(InteractableScript)
	target.collision_layer = 0
	target.collision_mask = 2
	target.monitoring = true
	target.interactionPrompt = prompt
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 30.0
	shape.shape = circle
	target.add_child(shape)
	host.add_child(target)
	target.position = position
	return target


func _actionEvent(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition
