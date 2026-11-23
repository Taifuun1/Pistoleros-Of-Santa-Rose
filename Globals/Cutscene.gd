extends Node

const DEFAULT_CUTSCENE_ARC := "Pistoleros Regroup"
const DEFAULT_CUTSCENE_NAME := "Finch Pond"
## Save snapshot format for exportState()/importState().
const STATE_FORMAT_VERSION := 1

var cutsceneArc = DEFAULT_CUTSCENE_ARC
var cutsceneName = DEFAULT_CUTSCENE_NAME

const PLAYED_CUTSCENES_DEFAULT = {
	"Finch Pond": false,
	"Pine Meadows": false,
	"Great Fall Ridge": false,
	"Blackberry Retreat": false,
	"Littlehill Grove": false
}

var playedCutscenes = PLAYED_CUTSCENES_DEFAULT.duplicate(true)


## Versioned save snapshot: the selected cutscene and the played flags.
func exportState() -> Dictionary:
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"cutsceneArc": cutsceneArc,
		"cutsceneName": cutsceneName,
		"playedCutscenes": playedCutscenes.duplicate(true),
	}


## Validates the whole payload before committing; malformed imports leave the
## current selection and flags untouched. Authored cutscenes are always present
## in the restored projection; a payload may add further known names.
func importState(state) -> Dictionary:
	if !(state is Dictionary) or int(state.get("formatVersion", -1)) != STATE_FORMAT_VERSION:
		return _failure("invalid_state")
	var arc = state.get("cutsceneArc", null)
	var name = state.get("cutsceneName", null)
	if typeof(arc) != TYPE_STRING or typeof(name) != TYPE_STRING:
		return _failure("invalid_state")
	if str(arc).is_empty() or str(name).is_empty():
		return _failure("invalid_state")
	var playedValue = state.get("playedCutscenes", null)
	if !(playedValue is Dictionary):
		return _failure("invalid_state")
	var played := PLAYED_CUTSCENES_DEFAULT.duplicate(true)
	for keyValue in playedValue:
		var key := str(keyValue)
		if key.is_empty() or typeof(playedValue[keyValue]) != TYPE_BOOL:
			return _failure("invalid_state")
		played[key] = bool(playedValue[keyValue])
	cutsceneArc = str(arc)
	cutsceneName = str(name)
	playedCutscenes = played
	return { "success": true, "reason": "" }


## New Game: forget played cutscenes and restore the default arc/name.
func resetForNewGame() -> void:
	cutsceneArc = DEFAULT_CUTSCENE_ARC
	cutsceneName = DEFAULT_CUTSCENE_NAME
	playedCutscenes = PLAYED_CUTSCENES_DEFAULT.duplicate(true)


## Commits one completed cutscene. This is the only production writer of the
## played flags: triggers arm a cutscene, while the cutscene scene calls this
## only after its terminating shot and successful gameplay shots. Committing an
## already-played name is idempotent.
func commitPlayed(cutsceneName: String) -> bool:
	if cutsceneName.is_empty():
		push_warning("Cutscene: cannot commit an empty cutscene name.")
		return false
	if _cutsceneData(cutsceneName) == null:
		push_warning("Cutscene: cannot commit missing cutscene '%s'." % cutsceneName)
		return false
	if bool(playedCutscenes.get(cutsceneName, false)):
		return true
	playedCutscenes[cutsceneName] = true
	return true


## True when the named cutscene's quest completion shots can apply right now.
## A cutscene that completes an objective stays inert until that objective is
## the quest's exact current objective, so a trigger cannot consume a story beat
## before its gameplay prerequisite. Played cutscenes are never live again.
func canPlayCutscene(cutsceneName: String) -> bool:
	if bool(playedCutscenes.get(cutsceneName, false)):
		return false
	var data = _cutsceneData(cutsceneName)
	if data == null:
		return false
	var startedQuests := {}
	var checkedQuests := {}
	var quests = _questsNode()
	for shotValue in data.get("shots", []):
		if typeof(shotValue) != TYPE_DICTIONARY:
			continue
		var shot := shotValue as Dictionary
		if str(shot.get("object", "")) != "quest":
			continue
		var shotData = shot.get("data", {})
		if !(shotData is Dictionary):
			continue
		var action := str(shotData.get("action", ""))
		var questId := str(shotData.get("quest_id", ""))
		if action == "start":
			startedQuests[questId] = true
			continue
		if action != "complete_objective":
			continue
		var objectiveId := str(shotData.get("objective_id", ""))
		if questId.is_empty() or objectiveId.is_empty():
			return false
		# A quest this cutscene starts itself has no current objective yet.
		if startedQuests.has(questId) or checkedQuests.has(questId):
			continue
		checkedQuests[questId] = true
		if quests == null:
			quests = _questsNode()
		if quests == null or !quests.has_method("isCurrentObjective"):
			return false
		if !bool(quests.call("isCurrentObjective", questId, objectiveId)):
			return false
	return true


## Player-facing prerequisite for an inert trigger. It names the current
## objective blocking the beat, or tells the player to watch a live cutscene.
func prerequisiteText(cutsceneName: String) -> String:
	if bool(playedCutscenes.get(cutsceneName, false)):
		return ""
	var data = _cutsceneData(cutsceneName)
	if data == null:
		return ""
	var startedQuests := {}
	var checkedQuests := {}
	var quests = _questsNode()
	for shotValue in data.get("shots", []):
		if typeof(shotValue) != TYPE_DICTIONARY:
			continue
		var shot := shotValue as Dictionary
		if str(shot.get("object", "")) != "quest":
			continue
		var shotData = shot.get("data", {})
		if !(shotData is Dictionary):
			continue
		var action := str(shotData.get("action", ""))
		var questId := str(shotData.get("quest_id", ""))
		if action == "start":
			startedQuests[questId] = true
			continue
		if action != "complete_objective":
			continue
		var objectiveId := str(shotData.get("objective_id", ""))
		if questId.is_empty() or objectiveId.is_empty():
			return "Complete the story prerequisite."
		if startedQuests.has(questId) or checkedQuests.has(questId):
			continue
		checkedQuests[questId] = true
		if quests == null or !quests.has_method("isCurrentObjective"):
			return "Complete the story prerequisite."
		if bool(quests.call("isCurrentObjective", questId, objectiveId)):
			continue
		var objectiveText := ""
		if quests.has_method("getCurrentObjectiveText"):
			objectiveText = str(quests.call("getCurrentObjectiveText", questId))
		return objectiveText if !objectiveText.strip_edges().is_empty() else "Complete the story prerequisite."
	return "Watch the cutscene"


## Pure payload audit for committed narrative state. SaveGame will call this
## before importing any domain; it never reads or mutates the live services.
## `arc` defaults to the live arc; a save audit passes its own arc value.
func narrativeErrors(played: Dictionary, questStates: Dictionary, memberKeys: Dictionary, arc := "") -> Array[String]:
	var errors: Array[String] = []
	var sourceArc: String = str(arc) if !str(arc).is_empty() else cutsceneArc
	for nameValue in played:
		if !bool(played[nameValue]):
			continue
		var name := str(nameValue)
		var data = _cutsceneDataFor(name, sourceArc)
		if data == null:
			errors.append("played cutscene '%s' has no data" % name)
			continue
		for shotValue in data.get("shots", []):
			if typeof(shotValue) != TYPE_DICTIONARY:
				continue
			var shot := shotValue as Dictionary
			var objectType := str(shot.get("object", ""))
			if objectType != "quest" and objectType != "party":
				continue
			var shotData = shot.get("data", {})
			if !(shotData is Dictionary):
				continue
			if objectType == "party":
				if str(shotData.get("action", "")) != "recruit":
					continue
				var member := str(shotData.get("member", ""))
				if !memberKeys.has(member):
					errors.append("cutscene '%s' recruits missing member '%s'" % [name, member])
				continue
			var action := str(shotData.get("action", ""))
			var questId := str(shotData.get("quest_id", ""))
			if action == "start":
				if !questStates.has(questId):
					errors.append("cutscene '%s' starts unknown quest '%s'" % [name, questId])
				continue
			if action != "complete_objective":
				continue
			var objectiveId := str(shotData.get("objective_id", ""))
			var state = questStates.get(questId, null)
			if !(state is Dictionary):
				errors.append("cutscene '%s' completes an unknown quest '%s'" % [name, questId])
				continue
			var completed = (state as Dictionary).get("completed_objective_ids", [])
			if !(completed is Array) or !(completed as Array).has(objectiveId):
				errors.append("cutscene '%s' completes missing objective '%s:%s'" % [name, questId, objectiveId])
	return errors


func _questsNode():
	return get_node_or_null("/root/Quests")


func _cutsceneData(cutsceneName: String):
	return _cutsceneDataFor(cutsceneName, cutsceneArc)


func _cutsceneDataFor(cutsceneName: String, arc: String):
	var path := "res://Data/Cutscenes/%s/%s.gd" % [arc, cutsceneName.capitalize().replace(" ", "")]
	if !ResourceLoader.exists(path):
		push_warning("Cutscene: no data for '%s' at %s." % [cutsceneName, path])
		return null
	var script = load(path)
	if script == null:
		return null
	var data = script.new().get("data")
	return data if data is Dictionary else null


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }
