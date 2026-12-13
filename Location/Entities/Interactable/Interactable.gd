extends Area2D

const SceneReferences = preload("res://Globals/SceneReferences.gd")

## Emitted once when the player uses this source, before the node frees itself.
signal used(sourceId)

## Stable generated-source id (empty for hand-placed interactables).
var sourceId := ""

var playerClose = false


func init(interactableType, interactableName, interactablePosition):
	var animations = load("res://Animations/Locations/{interactableType}/{interactableName}Animations.tscn".format({ "interactableType": interactableType, "interactableName": interactableName.capitalize().replace(" ", "") })).instantiate()
	animations.initAnimations("Sway")
	name = interactableName + str(Locations.actorId)
	animations.name = interactableName + str(Locations.actorId)
	Locations.actorId += 1
	animations.playAnimation("Sway")
	add_child(animations)
	
	position = interactablePosition + Vector2i(0, 3)

func _physics_process(_delta):
	if Input.is_action_just_pressed("INTERACT") and playerClose:
		# If the animation node supports launching a minigame, trigger it first
		var animNode = get_node_or_null(NodePath(name))
		if animNode != null and animNode.has_method("launchMinigame"):
			animNode.launchMinigame()
		if !sourceId.is_empty():
			used.emit(sourceId)
		var player := SceneReferences.locationPlayer(self)
		if player != null:
			player.paused = true
		queue_free()


func _on_body_entered(body):
	if body.name == "PlayerActor":
		playerClose = true
	if body.name == "PlayerActor":
		get_node("{name}".format({ "name": name })).playAnimation("Shake", true)

func _on_body_exited(body):
	if body.name == "PlayerActor":
		playerClose = false
