extends "res://Nodes/Interaction/LocationInteractable.gd"

## Explicit Overworld exit for generated Locations
## (Docs/System Design/Iterative/Generated Location Polish.md §8.1).
##
## No automatic border transition leaves a generated Location: the party leaves
## only through this interaction. The Overworld autoload already records the
## exact entry position and reseeds its spawn anchor, so it stays the single
## return source of truth.

const EXIT_PROMPT := "Leave Location"


func _ready() -> void:
	super()
	if interactionPrompt == "Interact":
		interactionPrompt = EXIT_PROMPT


func activate() -> void:
	if !canActivate():
		return
	if Locations == null or !Locations.has_method("enterOverworld"):
		push_warning("GeneratedLocationExit: the Overworld state is unavailable.")
		return
	Locations.enterOverworld()
	HelperFunctions.changeScene("overworld")
	activated.emit(self)
