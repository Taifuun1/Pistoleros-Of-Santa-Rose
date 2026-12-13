extends Node

## Debug-only quest-state engine (Docs/System Design/Debug Quest State.md).
##
## Applies authored milestones and ad-hoc objective states through the domain
## commands, then proves the result against the save audit. Inert in release
## builds; the panel/CLI (later phases) only call into this service.

signal stateApplied(report: Dictionary)

const MILESTONE_ROOT := "res://Data/Debug/QuestMilestones/"
const COMMANDS_SCRIPT := preload("res://Data/Debug/QuestDebugCommands.gd")
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"

## Test seam: null auto-detects the build; a bool forces the service on/off.
var enabledOverride = null
var _catalogCache = null


func isEnabled() -> bool:
	if enabledOverride != null:
		return bool(enabledOverride)
	return OS.is_debug_build()


## Authored milestones for one quest, or [] when the quest has no data file.
func getMilestones(questId: String) -> Array:
	var data := _milestoneData(questId)
	return (data.get("milestones", []) as Array).duplicate(true)


## Validates every authored milestone for every catalog quest.
## @return { success, reason, milestones, errors: Array[String] }
func validateAll() -> Dictionary:
	var errors: Array[String] = []
	var count := 0
	for definition in _sortedDefinitions():
		var questId := str(definition.quest_id)
		var milestones := getMilestones(questId)
		if milestones.is_empty():
			errors.append("quest '%s' has no milestone data" % questId)
			continue
		var seen := {}
		for entryValue in milestones:
			if !(entryValue is Dictionary):
				errors.append("quest '%s' has a non-dictionary milestone" % questId)
				continue
			var entry: Dictionary = entryValue
			var milestoneId := str(entry.get("id", "")).strip_edges()
			if milestoneId.is_empty() or seen.has(milestoneId):
				errors.append("quest '%s' has an empty or duplicate milestone id '%s'" % [questId, milestoneId])
				continue
			seen[milestoneId] = true
			count += 1
			var check := validateMilestoneEntry(questId, entry)
			for error in check.get("errors", []):
				errors.append("quest '%s' milestone '%s': %s" % [questId, milestoneId, str(error)])
	if errors.is_empty():
		return { "success": true, "reason": "", "milestones": count, "errors": [] }
	return { "success": false, "reason": "invalid_milestones", "milestones": count, "errors": errors }


## Validates one milestone dictionary in place (no state is changed).
## @return { success, reason, errors: Array[String] }
func validateMilestoneEntry(questId: String, entry: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var definition = _definition(questId)
	if definition == null:
		return { "success": false, "reason": "unknown_quest", "errors": ["unknown quest '%s'" % questId] }
	var completed := _validatedCompletedObjectives(definition, entry.get("completed_objectives", []), errors)
	var arc := str(entry.get("cutscene_arc", _dataArc(questId))).strip_edges()
	var cutscenes = entry.get("cutscenes", [])
	if !(cutscenes is Array):
		errors.append("cutscenes must be an Array")
	elif !cutscenes.is_empty() and arc.is_empty():
		errors.append("cutscenes need a cutscene_arc")
	else:
		for nameValue in cutscenes:
			if typeof(nameValue) != TYPE_STRING or str(nameValue).strip_edges().is_empty():
				errors.append("cutscene names must be non-empty strings")
				continue
			var pascal := str(nameValue).strip_edges().capitalize().replace(" ", "")
			if arc.is_empty() or !ResourceLoader.exists("res://Data/Cutscenes/%s/%s.gd" % [arc, pascal]):
				errors.append("cutscene '%s' has no data under arc '%s'" % [str(nameValue), arc])
	var commands = entry.get("commands", [])
	if !(commands is Array):
		errors.append("commands must be an Array")
	else:
		for commandValue in commands:
			if !(commandValue is Dictionary):
				errors.append("every command must be a Dictionary")
				continue
			var command: Dictionary = commandValue
			var commandCheck := COMMANDS_SCRIPT.validate(str(command.get("type", "")), command, { "quest_id": questId, "completed_objectives": completed })
			for error in commandCheck.get("errors", []):
				errors.append(str(error))
	var scene = entry.get("scene", null)
	if scene != null:
		var sceneCheck := _validateScene(scene)
		for error in sceneCheck.get("errors", []):
			errors.append(str(error))
	if errors.is_empty():
		return { "success": true, "reason": "", "errors": [] }
	return { "success": false, "reason": "invalid_milestone", "errors": errors }


## Applies one authored milestone. `options.apply_scene` also loads its entry
## scene; `options.seed` feeds the session reset.
func applyMilestone(questId: String, milestoneId: String, options := {}) -> Dictionary:
	if !isEnabled():
		return _failure("disabled")
	var entry := _milestoneEntry(questId, milestoneId)
	if entry.is_empty():
		return _failure("unknown_milestone")
	var check := validateMilestoneEntry(questId, entry)
	if !bool(check.get("success", false)):
		return { "success": false, "reason": str(check.get("reason", "invalid_milestone")), "errors": check.get("errors", []) }
	return _applyEntry(questId, entry, options)


## Applies an ad-hoc objective state through the same pipeline. Options may add
## `cutscene_arc`, `cutscenes`, `commands`, `scene`, `apply_scene` and `seed`.
func applyObjectives(questId: String, completedObjectiveIds: Array, options := {}) -> Dictionary:
	if !isEnabled():
		return _failure("disabled")
	var entry := {
		"id": "ad_hoc",
		"label": "Ad-hoc state",
		"completed_objectives": completedObjectiveIds.duplicate(),
		"cutscene_arc": str(options.get("cutscene_arc", _dataArc(questId))),
		"cutscenes": (options.get("cutscenes", []) as Array).duplicate(),
		"commands": (options.get("commands", []) as Array).duplicate(true),
		"scene": options.get("scene", null),
	}
	var check := validateMilestoneEntry(questId, entry)
	if !bool(check.get("success", false)):
		return { "success": false, "reason": str(check.get("reason", "invalid_milestone")), "errors": check.get("errors", []) }
	return _applyEntry(questId, entry, options)


func _applyEntry(questId: String, entry: Dictionary, options: Dictionary) -> Dictionary:
	var report := {}
	report["reset"] = NewGameCoordinator.resetDomains(get_tree().root, int(options.get("seed", 0)))
	var questCheck := _applyQuestState(questId, entry.get("completed_objectives", []))
	report["quests"] = questCheck
	if !bool(questCheck.get("success", false)):
		return { "success": false, "reason": str(questCheck.get("reason", "quest_import_failed")), "report": report }
	var cutsceneCheck := _applyCutsceneState(questId, entry)
	report["cutscenes"] = cutsceneCheck
	if !bool(cutsceneCheck.get("success", false)):
		return { "success": false, "reason": str(cutsceneCheck.get("reason", "cutscene_import_failed")), "report": report }
	var commandCheck := _applyCommands(questId, entry.get("commands", []))
	report["commands"] = commandCheck
	if !bool(commandCheck.get("success", false)):
		return { "success": false, "reason": str(commandCheck.get("reason", "command_failed")), "report": report }
	if bool(options.get("apply_scene", false)) and entry.get("scene", null) != null:
		var sceneCheck := _applyScene(entry.get("scene"))
		report["scene"] = sceneCheck
		if !bool(sceneCheck.get("success", false)):
			return { "success": false, "reason": str(sceneCheck.get("reason", "scene_failed")), "report": report }
	var audit := _audit()
	report["audit"] = audit
	var result := {
		"success": bool(audit.get("success", false)),
		"reason": "" if bool(audit.get("success", false)) else "audit_failed",
		"quest_id": questId,
		"milestone_id": str(entry.get("id", "")),
		"report": report,
	}
	stateApplied.emit(result)
	return result


## Builds and imports the completed-id state for the target quest; earlier
## catalog quests are completed so prerequisites and story history stay coherent.
func _applyQuestState(questId: String, completedValue) -> Dictionary:
	var completed: Array[String] = []
	if completedValue is Array:
		for idValue in completedValue:
			completed.append(str(idValue))
	var states := {}
	var reached := false
	for definition in _sortedDefinitions():
		var currentId := str(definition.quest_id)
		if currentId == questId:
			reached = true
			var status := "completed" if completed.size() >= definition.objectives.size() else "active"
			states[currentId] = { "status": status, "completed_objective_ids": completed.duplicate() }
			continue
		if reached:
			continue
		var full: Array[String] = []
		for objective in definition.objectives:
			full.append(str(objective.objective_id))
		states[currentId] = { "status": "completed", "completed_objective_ids": full }
	if !reached:
		return _failure("unknown_quest")
	return Quests.importState({
		"formatVersion": Quests.STATE_FORMAT_VERSION,
		"currentMainQuestLevel": Quests.currentMainQuestLevel.duplicate(true),
		"states": states,
	})


## Imports the milestone's played flags under its authored arc. Flags from other
## arcs are deliberately left unplayed: the save audit resolves every played name
## under the single live arc.
func _applyCutsceneState(questId: String, entry: Dictionary) -> Dictionary:
	var arc := str(entry.get("cutscene_arc", _dataArc(questId))).strip_edges()
	var names: Array = entry.get("cutscenes", [])
	var played: Dictionary = Cutscene.playedCutscenes.duplicate(true)
	for nameValue in names:
		played[str(nameValue)] = true
	if !arc.is_empty():
		Cutscene.cutsceneArc = arc
	if !names.is_empty():
		Cutscene.cutsceneName = str(names[names.size() - 1])
	Cutscene.cutsceneName = Cutscene.cutsceneName if !str(Cutscene.cutsceneName).is_empty() else Cutscene.DEFAULT_CUTSCENE_NAME
	return Cutscene.importState({
		"formatVersion": Cutscene.STATE_FORMAT_VERSION,
		"cutsceneArc": Cutscene.cutsceneArc,
		"cutsceneName": Cutscene.cutsceneName,
		"playedCutscenes": played,
	})


func _applyCommands(questId: String, commands) -> Dictionary:
	if !(commands is Array):
		return _failure("invalid_commands")
	for commandValue in commands:
		var command: Dictionary = commandValue
		var applied: Dictionary = COMMANDS_SCRIPT.apply(str(command.get("type", "")), command, { "quest_id": questId })
		if !bool(applied.get("success", false)):
			return { "success": false, "reason": "command_failed", "command": command, "error": applied }
	return { "success": true, "reason": "" }



## Validates and loads a milestone's entry scene.
func _applyScene(sceneValue) -> Dictionary:
	var check := _validateScene(sceneValue)
	if !bool(check.get("success", false)):
		return check
	var scene: Dictionary = sceneValue
	var manager = HelperFunctions.sceneManagerNode()
	if manager == null:
		return _failure("scene_manager_unavailable")
	var key := str(scene.get("key", ""))
	var context := {}
	if key == "overworld":
		Overworld.setSpawn(scene.get("chunk"), scene.get("tile"))
	else:
		var locationId := str(scene.get("location", "")).strip_edges()
		context = { "location": locationId, "playerPosition": scene.get("playerPosition", Vector2i.ZERO) }
		if bool(scene.get("isTown", false)):
			Locations.enterTown(locationId)
		else:
			Locations.enterNonTownLocation(locationId)
	HelperFunctions.changeSceneWhenReady(key, context)
	return { "success": true, "reason": "", "key": key, "context": context }


func _validateScene(sceneValue) -> Dictionary:
	if !(sceneValue is Dictionary):
		return { "success": false, "reason": "invalid_scene", "errors": ["scene must be a Dictionary"] }
	var scene: Dictionary = sceneValue
	var key := str(scene.get("key", ""))
	if key == "pregenerated_location":
		if str(scene.get("location", "")).strip_edges().is_empty():
			return { "success": false, "reason": "invalid_scene", "errors": ["pregenerated scene needs a location"] }
		var position = scene.get("playerPosition", Vector2i.ZERO)
		if typeof(position) != TYPE_VECTOR2I:
			return { "success": false, "reason": "invalid_scene", "errors": ["playerPosition must be a Vector2i"] }
		return { "success": true, "reason": "", "errors": [] }
	if key == "overworld":
		if typeof(scene.get("chunk", null)) != TYPE_VECTOR2I or typeof(scene.get("tile", null)) != TYPE_VECTOR2I:
			return { "success": false, "reason": "invalid_scene", "errors": ["overworld scene needs Vector2i chunk/tile"] }
		return { "success": true, "reason": "", "errors": [] }
	return { "success": false, "reason": "unsupported_scene_key", "errors": ["unsupported scene key '%s' (phase 1: pregenerated_location, overworld)" % key] }


## Post-apply proof: the applied state must survive the real save audit.
func _audit() -> Dictionary:
	var saveGame = get_node_or_null("/root/SaveGame")
	if saveGame == null or !saveGame.has_method("exportPayload") or !saveGame.has_method("validatePayload"):
		return _failure("save_game_unavailable")
	var payload: Dictionary = saveGame.exportPayload()
	if payload.is_empty():
		return _failure("payload_unavailable")
	return saveGame.validatePayload(payload)


func _milestoneData(questId: String) -> Dictionary:
	var path := MILESTONE_ROOT + questId + ".gd"
	if !ResourceLoader.exists(path):
		return {}
	var script = load(path)
	if script == null:
		return {}
	var instance = script.new()
	var value = instance.get("data")
	var data: Dictionary = value.duplicate(true) if value is Dictionary else {}
	if instance is Node:
		instance.free()
	return data


func _dataArc(questId: String) -> String:
	return str(_milestoneData(questId).get("cutscene_arc", ""))


func _milestoneEntry(questId: String, milestoneId: String) -> Dictionary:
	for value in getMilestones(questId):
		var entry: Dictionary = value
		if str(entry.get("id", "")) == milestoneId:
			return entry
	return {}


func _catalog():
	if _catalogCache == null:
		_catalogCache = load(CATALOG_PATH)
	return _catalogCache


func _sortedDefinitions() -> Array:
	var catalog = _catalog()
	if catalog == null:
		return []
	var definitions := []
	for definition in catalog.definitions:
		definitions.append(definition)
	definitions.sort_custom(func(a, b):
		if int(a.sort_order) == int(b.sort_order):
			return str(a.quest_id) < str(b.quest_id)
		return int(a.sort_order) < int(b.sort_order)
	)
	return definitions


func _definition(questId: String):
	for definition in _sortedDefinitions():
		if str(definition.quest_id) == questId:
			return definition
	return null


## Sequentially validates objective ids: known, unique, and prerequisite-ordered.
func _validatedCompletedObjectives(definition, value, errors: Array[String]) -> Array[String]:
	var completed: Array[String] = []
	if !(value is Array):
		errors.append("completed_objectives must be an Array")
		return completed
	for idValue in value:
		if typeof(idValue) != TYPE_STRING:
			errors.append("completed objective ids must be strings")
			return completed
		var objectiveId := str(idValue)
		if definition.objectiveIndex(objectiveId) < 0:
			errors.append("unknown objective '%s'" % objectiveId)
			return completed
		if completed.has(objectiveId):
			errors.append("duplicate objective '%s'" % objectiveId)
			return completed
		if !definition.prerequisitesMet(objectiveId, completed):
			errors.append("objective '%s' is completed before its prerequisites" % objectiveId)
			return completed
		completed.append(objectiveId)
	return completed


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }

