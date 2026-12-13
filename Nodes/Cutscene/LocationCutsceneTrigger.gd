extends Area2D

## Cutscene trigger for scenes that are not BaseLocations: the Lazysprings Town
## (the Trail Return join beat) and the Overworld arrival approach. It applies the
## same authored gate as a Location trigger, selects the arc and routes straight
## into the cutscene scene; the cutscene's `nextLocation` decides where the player
## lands afterwards.

@export var cutsceneArc := "Bank Robbery"
@export var cutsceneName := ""
## Quest that must be completed before this beat can fire (quest entry).
@export var requiresQuestCompleted := ""
## Quest that must already be known.
@export var requiresQuest := ""
## Cutscene that must already have played.
@export var requiresCutscene := ""
## "quest_id:objective_id" that must be completed.
@export var requiresObjectiveCompleted := ""
## The arrival/return beat only applies while the world is On Trail.
@export var onlyOnTrail := false


func _ready() -> void:
	if _alreadyPlayed():
		queue_free()
		return
	body_entered.connect(_on_body_entered)


func _on_body_entered(_body: Node2D) -> void:
	if !canFire():
		return
	Cutscene.cutsceneArc = cutsceneArc
	Cutscene.cutsceneName = cutsceneName
	HelperFunctions.changeSceneWhenReady("cutscene")


func canFire() -> bool:
	if cutsceneName.is_empty() or _alreadyPlayed():
		return false
	if onlyOnTrail and !Locations.isOnTrail():
		return false
	if !cutsceneArc.is_empty():
		Cutscene.cutsceneArc = cutsceneArc
	if !Cutscene.canPlayCutscene(cutsceneName):
		return false
	return Cutscene.canTrigger({
		"requiresQuestCompleted": requiresQuestCompleted,
		"requiresQuest": requiresQuest,
		"requiresCutscene": requiresCutscene,
		"requiresObjectiveCompleted": requiresObjectiveCompleted,
	})


func _alreadyPlayed() -> bool:
	return !cutsceneName.is_empty() and bool(Cutscene.playedCutscenes.get(cutsceneName, false))
