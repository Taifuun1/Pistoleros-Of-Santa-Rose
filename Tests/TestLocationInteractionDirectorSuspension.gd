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
	_check(director.promptLabel.visible and director.promptLabel.text == "Near", "the prompt names the selected target")

	director.setSuspended(true)
	await _physicsFrames(3)
	_check(director.getBestTarget() == null, "suspension clears the current target")
	_check(!director.promptLabel.visible, "suspension hides the prompt")
	director._unhandled_input(_actionEvent("INTERACT"))
	_check(count[0] == 0, "suspended INTERACT activates nothing")

	director.setSuspended(false)
	await _physicsFrames(3)
	_check(director.getBestTarget() == target, "resuming selects a fresh target")
	_check(director.promptLabel.visible and director.promptLabel.text == "Near", "resuming restores the prompt")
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
