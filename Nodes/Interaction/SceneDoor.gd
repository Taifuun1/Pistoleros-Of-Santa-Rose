extends "res://Nodes/Interaction/LocationInteractable.gd"

## Authored door between a Town and an interior Location (Bank Robbery B3.4).
## A plain scene change keeps Town interiors out of the vendor catalog and needs
## no BaseLocation exit, so the saloon and the Snakeflats bank can be entered and
## left without new Systems.

@export var targetLocation := ""
@export var targetSceneKey := "pregenerated_location"
@export var targetPosition := Vector2i.ZERO
@export var targetIsTown := false
@export var useOverworld := false
## Optional per-door marker; the scene's default arrow is used when empty.
@export var iconTexture: Texture2D:
	set(value):
		iconTexture = value
		if is_node_ready():
			_applyIcon()


func _ready() -> void:
	super()
	_applyIcon()


func _applyIcon() -> void:
	if iconTexture == null:
		return
	var floating = get_node_or_null("FloatingIcon")
	if floating != null:
		floating.icon = iconTexture


func activate() -> void:
	if !canActivate():
		return
	if useOverworld:
		Locations.currentQuest = ""
		Locations.enterOverworld()
		HelperFunctions.changeScene("overworld")
		activated.emit(self)
		return
	var locationId := targetLocation.strip_edges()
	if locationId.is_empty():
		push_warning("SceneDoor: no target Location authored.")
		return
	if targetIsTown:
		Locations.enterTown(locationId)
	else:
		Locations.enterNonTownLocation(locationId)
	Locations.currentLocation = { "location": locationId, "playerPosition": targetPosition }
	HelperFunctions.changeScene(targetSceneKey, { "location": locationId, "playerPosition": targetPosition })
	activated.emit(self)
