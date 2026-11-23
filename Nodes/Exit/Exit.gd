extends Area2D


@export var exitTo: Dictionary
## Cutscene name that must have played before this exit opens. Tutorial exits
## use it so no story beat can be skipped by walking past its trigger.
@export var requiresCutscene := ""


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if !isUnlocked():
		return
	$"../../..".exitLocation(body, exitTo)


## Locked exits stay inert until their required cutscene has played.
func isUnlocked() -> bool:
	return requiresCutscene.is_empty() or bool(Cutscene.playedCutscenes.get(requiresCutscene, false))
