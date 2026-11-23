extends "res://Nodes/Interaction/LocationInteractable.gd"


@export var exitTo: Dictionary
## Cutscene name that must have played before this exit opens. Tutorial exits
## use it so no story beat can be skipped by walking past its trigger.
@export var requiresCutscene := ""


func _ready() -> void:
	super._ready()
	body_entered.connect(_on_exit_body_entered)
	_refreshPrompt()
	var quests = get_node_or_null("/root/Quests")
	if quests != null and quests.has_signal("questStateChanged") and !quests.questStateChanged.is_connected(_on_quest_state_changed):
		quests.questStateChanged.connect(_on_quest_state_changed)


func _on_exit_body_entered(body: Node2D) -> void:
	if !isUnlocked():
		return
	$"../../..".exitLocation(body, exitTo)


func _on_quest_state_changed(_questId: String) -> void:
	_refreshPrompt()


## While locked, the shared interaction prompt names the blocking objective.
## Unlocked exits expose no interaction target and keep their automatic entry.
func _refreshPrompt() -> void:
	if isUnlocked():
		return
	var text := Cutscene.prerequisiteText(requiresCutscene)
	interactionPrompt = text if !text.strip_edges().is_empty() else "Locked"


func canActivate() -> bool:
	return enabled and playerNearby and !isUnlocked()


## Locked exits stay inert until their required cutscene has played.
func isUnlocked() -> bool:
	return requiresCutscene.is_empty() or bool(Cutscene.playedCutscenes.get(requiresCutscene, false))
