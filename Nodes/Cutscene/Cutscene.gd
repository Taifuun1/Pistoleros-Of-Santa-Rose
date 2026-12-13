extends Area2D

## Authored Bank Robbery trigger gate in front of a Location cutscene.
## `cutsceneArc` selects the arc before gating so the data file, the setting path
## and the played/availability lookup all resolve under the same arc.
## Every requirement is optional; an empty value applies no condition.

@export var cutsceneName: String
@export var cutsceneArc := ""
## Quest that must be completed before this beat can fire (quest entry).
@export var requiresQuestCompleted := ""
## Cutscene that must already have played (follow-up beats).
@export var requiresCutscene := ""
## "quest_id:objective_id" that must be completed (victory-gated after-fight beats).
@export var requiresObjectiveCompleted := ""


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if !canFire():
		return
	var host := _cutsceneHost()
	if host == null:
		push_warning("Cutscene: no Location owns the cutscene trigger '%s'." % cutsceneName)
		return
	host.playCutscene(body, cutsceneName)


## The owning Location, found by walking up: authored triggers exist both under
## `Cutscenes/<name>/` and as direct Location children.
func _cutsceneHost() -> Node:
	var node := get_parent()
	while node != null:
		if node.has_method("playCutscene"):
			return node
		node = node.get_parent()
	return null


## Shared gate for cutscene triggers: arc selection plus the authored
## requirements. Returns false without changing state when a requirement fails.
func canFire() -> bool:
	if !cutsceneArc.is_empty():
		Cutscene.cutsceneArc = cutsceneArc
	if cutsceneName.is_empty():
		return false
	return Cutscene.canTrigger({
		"requiresQuestCompleted": requiresQuestCompleted,
		"requiresCutscene": requiresCutscene,
		"requiresObjectiveCompleted": requiresObjectiveCompleted,
	})
