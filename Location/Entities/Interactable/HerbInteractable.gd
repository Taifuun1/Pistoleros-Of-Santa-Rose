extends "res://Nodes/Interaction/LocationInteractable.gd"

## Persistent generated herb
## (Docs/System Design/Iterative/Generated Location Polish.md §12.2, §13).
##
## The world plant is the interaction target; the Location map launches Clean Cut
## and the active expedition accepts the result. The node is removed only after
## that owner accepts it, so cancelling or a refused result leaves the plant.

const HERB_DATA = preload("res://Data/Herbs/HerbData.gd")

## Stable generated-source id and the authored herb definition id.
var sourceId := ""
var herbId := ""
## The map that launched the harvest, set at display time.
var locationMap: Node = null

var _art: Node = null


func _ready() -> void:
	super()
	if interactionPrompt == "Interact":
		interactionPrompt = "Pick herbs"
	_buildArt()


## Position-only init: the record already supplies the herb definition.
func init(_interactableType, _interactableName, interactablePosition) -> void:
	position = interactablePosition


func _buildArt() -> void:
	var data = HERB_DATA.new()
	var herb: Dictionary = data.getHerb(herbId)
	data.free()
	if herb.is_empty():
		return
	var animationPath := str(herb.get("worldAnimation", ""))
	if !animationPath.is_empty() and ResourceLoader.exists(animationPath):
		_art = load(animationPath).instantiate()
		_art.name = "Herb"
		_art.initAnimations("Sway")
		add_child(_art)
		_art.playAnimation("Sway")
		return
	var texturePath := str(herb.get("worldTexture", ""))
	if texturePath.is_empty() or !ResourceLoader.exists(texturePath):
		return
	var sprite := Sprite2D.new()
	sprite.name = "Herb"
	sprite.texture = load(texturePath)
	add_child(sprite)
	_art = sprite


func activate() -> void:
	if !canActivate():
		return
	if locationMap == null or !locationMap.has_method("requestHerbHarvest"):
		push_warning("HerbInteractable: no harvest owner for '%s'." % herbId)
		return
	locationMap.requestHerbHarvest(self)
	activated.emit(self)
