extends "res://Nodes/Interaction/LocationInteractable.gd"


@export var exitTo: Dictionary
## Cutscene name that must have played before this exit opens. Tutorial exits
## use it so no story beat can be skipped by walking past its trigger.
@export var requiresCutscene := ""


func _ready() -> void:
	super._ready()
	body_entered.connect(_on_exit_body_entered)


func _on_exit_body_entered(body: Node2D) -> void:
	if !isUnlocked():
		return
	$"../../..".exitLocation(body, exitTo)


## Exits are automatic when unlocked. Locked exits are intentionally not
## interaction targets: the blocking objective belongs in the Journal, not in a
## world-space quest label above the doorway.
func canActivate() -> bool:
	return false


## Locked exits stay inert until their required cutscene has played.
func isUnlocked() -> bool:
	return requiresCutscene.is_empty() or bool(Cutscene.playedCutscenes.get(requiresCutscene, false))
