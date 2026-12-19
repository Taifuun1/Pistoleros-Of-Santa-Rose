extends "res://Nodes/Interaction/LocationInteractable.gd"

## Poker table interaction target inside a Town saloon
## (Docs/System Design/Iterative/Shared Economy and Poker Implementation Plan.md §6.1).

@export var town_id := ""


func _ready() -> void:
	super()
	if interactionPrompt == "Interact":
		interactionPrompt = "Play Poker"


func activate() -> void:
	if !canActivate():
		return
	var sceneManager = HelperFunctions.sceneManagerNode()
	if sceneManager == null or !sceneManager.has_method("openPoker"):
		push_warning("PokerTableInteractable: Poker navigation is unsupported without the Scene Manager.")
		return
	if !bool(sceneManager.openPoker({ "town_id": town_id })):
		return
	activated.emit(self)