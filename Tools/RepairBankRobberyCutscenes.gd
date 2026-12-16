extends SceneTree

## One-off authoring pass for the Bank Robbery cutscene data
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, Cutscene trigger
## contract). Rewrites the 12 scripts with:
##   - canonical actor names, types and stage positions;
##   - staged `animation`/`move`/`particles` shots in place of prose actions;
##   - the authored quest shots (one completion owner per objective);
##   - `????` speaker labels for Wyatt Garrett before his introduction;
##   - `nextCutscene` chains, scene-key `nextLocation` hand-offs and the ranch's
##     `nextEncounter` Shootout hand-off.
##
##   godot --headless --path . --script res://Tools/RepairBankRobberyCutscenes.gd

const ROOT := "res://Data/Cutscenes/Bank Robbery/"
const ARC := "Bank Robbery"
const PARTY_TYPE := "Named People"

const FILES := [
	"ArrivalToLazysprings",
	"TalkAtSaloon",
	"TexasFreedomRanch",
	"TexasFreedomFightEnd",
	"TexasFreedomEscape",
	"BreweryAfterMoney",
	"ArrivalAtSnakeflats",
	"InTheBank",
	"OutsideBank",
	"AfterFight",
	"WGLeavesWithGwyneth",
	"AfterRobberySaloon",
]

## Renames applied to actor entries and dialog speakers.
const RENAMES := {
	"Gwyneth": "Gwyneth Remington",
	"Walker": "Walker Langley",
	"Morrison": "Morrison Branson",
	"Manuel": "Manuel Cárdenas",
	"Law Keeper": "Wyatt Garrett",
}


## Canonical actor layouts per cutscene. `type` selects the legacy fallback
## folder; the registry resolves the actual animation set by actor id.
func _layouts() -> Dictionary:
	var layouts := {}
	layouts["ArrivalToLazysprings"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(190, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(240, 250)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(290, 240)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(340, 250)},
	]
	layouts["TalkAtSaloon"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(250, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(310, 250)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(370, 240)},
		{"name": "Morrison Branson", "type": PARTY_TYPE, "position": Vector2i(430, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(310, 200)},
	]
	layouts["TexasFreedomRanch"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(220, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(270, 250)},
		{"name": "Morrison Branson", "type": PARTY_TYPE, "position": Vector2i(320, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(370, 250)},
		{"name": "Texas Freedom", "type": PARTY_TYPE, "position": Vector2i(520, 240)},
	]
	layouts["TexasFreedomFightEnd"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(230, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(280, 250)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(330, 240)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(380, 250)},
		{"name": "Texas Freedom", "type": PARTY_TYPE, "position": Vector2i(520, 240)},
	]
	layouts["TexasFreedomEscape"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(250, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(300, 250)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(350, 240)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(400, 250)},
		{"name": "Morrison Branson", "type": PARTY_TYPE, "position": Vector2i(450, 250)},
	]
	layouts["BreweryAfterMoney"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(260, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(320, 250)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(380, 240)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(440, 250)},
	]
	layouts.merge(_layouts_b())
	return layouts


func _layouts_b() -> Dictionary:
	var layouts := {}
	layouts["ArrivalAtSnakeflats"] = [
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(270, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(330, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(390, 240)},
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(450, 250)},
	]
	layouts["InTheBank"] = [
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(240, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(290, 250)},
		{"name": "Morrison Branson", "type": PARTY_TYPE, "position": Vector2i(340, 240)},
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(390, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(440, 250)},
		{"name": "Bank Assistant", "type": PARTY_TYPE, "position": Vector2i(540, 230)},
	]
	layouts["OutsideBank"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(240, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(290, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(340, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(390, 250)},
		{"name": "Snakeflats Sheriff", "type": PARTY_TYPE, "position": Vector2i(720, 240)},
		{"name": "Wyatt Garrett", "type": PARTY_TYPE, "position": Vector2i(780, 240)},
		{"name": "Deputy", "type": PARTY_TYPE, "position": Vector2i(840, 250)},
	]
	layouts["AfterFight"] = [
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(250, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(300, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(350, 240)},
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(400, 250)},
		{"name": "Snakeflats Sheriff", "type": PARTY_TYPE, "position": Vector2i(540, 250)},
		{"name": "Wyatt Garrett", "type": PARTY_TYPE, "position": Vector2i(580, 240)},
	]
	layouts["WGLeavesWithGwyneth"] = [
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(700, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(310, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(360, 240)},
		{"name": "Wyatt Garrett", "type": PARTY_TYPE, "position": Vector2i(520, 240)},
		{"name": "Gwyneth Remington", "type": PARTY_TYPE, "position": Vector2i(580, 250)},
	]
	layouts["AfterRobberySaloon"] = [
		{"name": "Walker Langley", "type": PARTY_TYPE, "position": Vector2i(260, 240)},
		{"name": "Aiyana", "type": PARTY_TYPE, "position": Vector2i(320, 250)},
		{"name": "Manuel Cárdenas", "type": PARTY_TYPE, "position": Vector2i(380, 240)},
		{"name": "Morrison Branson", "type": PARTY_TYPE, "position": Vector2i(440, 250)},
	]
	return layouts



## Staged replacements for each prose `action` shot, in shot order per cutscene.
func _action_shots() -> Dictionary:
	var actions := {}
	actions["InTheBank"] = [
		[
			{"object": "particles", "data": {"source": "setting", "node": "SafeExplosion", "blocking": false}},
			{"object": "wait", "data": {"time": 0.8}},
		],
		[
			{"object": "move", "data": {"blocking": true, "duration": 0.8, "moves": [
				{"actor": "Walker Langley", "position": Vector2i(480, 240)},
				{"actor": "Aiyana", "position": Vector2i(500, 250)},
				{"actor": "Morrison Branson", "position": Vector2i(520, 250)},
				{"actor": "Gwyneth Remington", "position": Vector2i(540, 240)},
				{"actor": "Manuel Cárdenas", "position": Vector2i(560, 250)},
			]}},
		],
	]
	actions["OutsideBank"] = [
		[{"object": "wait", "data": {"time": 0.6}}],
		[
			{"object": "animation", "data": {"blocking": false, "animations": [
				{"actor": "Snakeflats Sheriff", "animation": "Walk"},
				{"actor": "Wyatt Garrett", "animation": "Walk"},
			]}},
			{"object": "move", "data": {"blocking": true, "duration": 1.0, "moves": [
				{"actor": "Snakeflats Sheriff", "position": Vector2i(520, 240)},
				{"actor": "Wyatt Garrett", "position": Vector2i(580, 240)},
			]}},
		],
		[
			{"object": "animation", "data": {"blocking": false, "animations": [
				{"actor": "Gwyneth Remington", "animation": "Shoot Revolver"},
			]}},
			{"object": "wait", "data": {"time": 0.4}},
		],
		[
			{"object": "animation", "data": {"blocking": false, "animations": [
				{"actor": "Deputy", "animation": "Walk"},
			]}},
			{"object": "move", "data": {"blocking": true, "duration": 0.8, "moves": [
				{"actor": "Deputy", "position": Vector2i(660, 250)},
			]}},
		],
		[
			{"object": "animation", "data": {"blocking": false, "animations": [
				{"actor": "Gwyneth Remington", "animation": "Shoot Revolver"},
				{"actor": "Aiyana", "animation": "Shoot Revolver"},
				{"actor": "Manuel Cárdenas", "animation": "Shoot Revolver"},
				{"actor": "Snakeflats Sheriff", "animation": "Shoot Revolver"},
				{"actor": "Wyatt Garrett", "animation": "Shoot Revolver"},
			]}},
			{"object": "wait", "data": {"time": 1.0}},
		],
	]
	actions["AfterFight"] = [
		[{"object": "wait", "data": {"time": 0.8}}],
		[
			{"object": "animation", "data": {"blocking": true, "animations": [
				{"actor": "Wyatt Garrett", "animation": "Shoot Revolver"},
			]}},
			{"object": "wait", "data": {"time": 0.4}},
		],
		[
			{"object": "move", "data": {"blocking": true, "duration": 0.6, "moves": [
				{"actor": "Wyatt Garrett", "position": Vector2i(480, 240)},
				{"actor": "Gwyneth Remington", "position": Vector2i(500, 245)},
			]}},
		],
	]
	actions["WGLeavesWithGwyneth"] = [
		[
			{"object": "animation", "data": {"blocking": false, "animations": [
				{"actor": "Walker Langley", "animation": "Walk"},
			]}},
			{"object": "move", "data": {"blocking": true, "duration": 1.2, "moves": [
				{"actor": "Walker Langley", "position": Vector2i(360, 240)},
			]}},
		],
	]
	return actions


## Shots inserted before the first authored shot.
func _preludes() -> Dictionary:
	var preludes := {}
	var walkers := []
	var moves := []
	for entry in _layouts()["ArrivalToLazysprings"]:
		walkers.append({"actor": entry.name, "animation": "Walk"})
		var target: Vector2i = entry.position
		moves.append({"actor": entry.name, "position": Vector2i(target.x + 60, target.y)})
	preludes["ArrivalToLazysprings"] = [
		{"object": "animation", "data": {"blocking": false, "animations": walkers}},
		{"object": "move", "data": {"blocking": true, "duration": 1.2, "moves": moves}},
	]
	return preludes



## Quest shots appended after the last dialog. `start` is inserted first.
func _quest_shots() -> Dictionary:
	var quests := {}
	quests["ArrivalToLazysprings"] = [
		{"object": "quest", "data": {"action": "start", "quest_id": "bank_robbery"}},
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "arrive_in_lazysprings"}},
	]
	quests["TalkAtSaloon"] = [
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "plan_the_continental_robbery"}},
	]
	quests["BreweryAfterMoney"] = [
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "prepare_for_snakeflats"}},
	]
	quests["ArrivalAtSnakeflats"] = [
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "travel_to_snakeflats"}},
	]
	quests["InTheBank"] = [
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "rob_the_snakeflats_bank"}},
	]
	quests["AfterRobberySaloon"] = [
		{"object": "quest", "data": {"action": "complete_objective", "quest_id": "bank_robbery", "objective_id": "return_to_lazysprings"}},
	]
	return quests


func _chains() -> Dictionary:
	return {
		"TexasFreedomFightEnd": {"arc": ARC, "name": "Texas Freedom Escape"},
		"InTheBank": {"arc": ARC, "name": "Outside Bank"},
		"AfterFight": {"arc": ARC, "name": "W G Leaves With Gwyneth"},
	}


func _handoffs() -> Dictionary:
	var town := {"sceneKey": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true}
	var saloon := {"sceneKey": "pregenerated_location", "location": "Lazysprings Saloon", "playerPosition": Vector2i(320, 330)}
	var snakeflats := {"sceneKey": "pregenerated_location", "location": "Snakeflats", "playerPosition": Vector2i(320, 330)}
	var street := {"sceneKey": "pregenerated_location", "location": "Snakeflats", "playerPosition": Vector2i(340, 300)}
	return {
		"ArrivalToLazysprings": town,
		"TalkAtSaloon": saloon,
		"TexasFreedomEscape": {"overworld": true},
		"BreweryAfterMoney": town,
		"ArrivalAtSnakeflats": snakeflats,
		"OutsideBank": street,
		"WGLeavesWithGwyneth": {"overworld": true},
		"AfterRobberySaloon": town,
	}


## Beats whose hand-off is a quest Shootout instead of a Location.
func _encounterHandoffs() -> Dictionary:
	return {
		"TexasFreedomRanch": {
			"encounterPath": "res://Data/Shootout/Encounters/TexasFreedomStandoff.gd",
			"zoneId": "wild_west",
			"questId": "bank_robbery",
			"objectiveId": "get_horses_from_texas_freedom",
			"band": "early",
			"origin": {"sceneKey": "overworld"},
		},
	}


## Wyatt Garrett is the Law Keeper in disguise: his lines render as `????` until
## the authored introduction line. `all` labels every line; otherwise the label
## stops at the first line containing the reveal marker.
## Wyatt Garrett is the Law Keeper in disguise: his lines render as `????` until
## the authored introduction line (`OutsideBank` labels all his lines).
func _repair(base: String) -> void:
	var path := ROOT + base + ".gd"
	if !FileAccess.file_exists(path):
		push_error("RepairBankRobberyCutscenes: missing " + path)
		return
	var probe = load(path).new()
	var data: Dictionary = probe.data.duplicate(true)
	var layouts := _layouts()
	data["setting"] = {"quest": ARC, "location": str(data.get("setting", {}).get("location", ""))}
	data["actors"] = layouts[base]
	data["initialCameraPosition"] = Vector2i(320, 220)

	var actions: Array = _action_shots().get(base, [])
	var action_index := 0
	var quests := _quest_shots()
	var start_shots := []
	if quests.has(base) and str((quests[base] as Array)[0].data.action) == "start":
		start_shots.append((quests[base] as Array)[0])
	var shots := []
	var authored: Array = data.get("shots", [])
	var has_prelude: bool = !authored.is_empty() and str((authored as Array)[0].get("object", "")) == "animation"
	if !has_prelude:
		shots.append_array(_preludes().get(base, []))
	shots.append_array(start_shots)
	var reveal_seen := false
	var reveal_marker := "Deputy Marshal"
	var all_wyatt_lines := base == "OutsideBank"
	for shotValue in data.get("shots", []):
		if !(shotValue is Dictionary):
			continue
		var shot: Dictionary = (shotValue as Dictionary).duplicate(true)
		var objectType := str(shot.get("object", ""))
		if objectType == "quest":
			# Re-authored below so repeated runs cannot duplicate completions.
			continue
		if objectType == "action":
			if action_index < actions.size():
				shots.append_array(actions[action_index])
			action_index += 1
			continue
		if objectType == "dialog":
			var shotData: Dictionary = shot.get("data", {})
			var actor := str(shotData.get("actor", ""))
			actor = str(RENAMES.get(actor, actor))
			shotData["actor"] = actor
			var label := ""
			if actor == "Wyatt Garrett":
				var text := str(shotData.get("text", ""))
				if all_wyatt_lines:
					label = "????"
				elif !reveal_seen:
					if text.contains(reveal_marker):
						reveal_seen = true
					else:
						label = "????"
			if !label.is_empty():
				shotData["speaker"] = label
			shot["data"] = shotData
		shots.append(shot)

	if quests.has(base):
		for index in range(start_shots.size(), (quests[base] as Array).size()):
			shots.append(quests[base][index])
	data["shots"] = shots
	var chains := _chains()
	if chains.has(base):
		data["nextCutscene"] = chains[base]
		data.erase("nextLocation")
	else:
		data.erase("nextCutscene")
	var handoffs := _handoffs()
	if handoffs.has(base):
		data["nextLocation"] = handoffs[base]
	var encounters := _encounterHandoffs()
	if encounters.has(base):
		data.erase("nextLocation")
		data["nextEncounter"] = encounters[base]

	_write(path, data)
	print("Repaired ", base)



func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for base in FILES:
		_repair(base)
	quit()


func _write(path: String, data: Dictionary) -> void:
	var text := "\nvar data = " + _to_gd(data, 0) + "\n"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("RepairBankRobberyCutscenes: cannot write " + path)
		return
	file.store_string(text)
	file.close()


## House-style GDScript literal writer for the authored data dictionaries.
func _to_gd(value, indent: int) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var keys: Array = (value as Dictionary).keys()
			if keys.is_empty():
				return "{}"
			var pad := "\t".repeat(indent + 1)
			var entries := []
			for key in keys:
				entries.append("%s\"%s\": %s" % [pad, str(key), _to_gd((value as Dictionary)[key], indent + 1)])
			return "{\n" + ",\n".join(entries) + "\n" + "\t".repeat(indent) + "}"
		TYPE_ARRAY:
			if (value as Array).is_empty():
				return "[]"
			var pad := "\t".repeat(indent + 1)
			var items := []
			for item in value:
				items.append(pad + _to_gd(item, indent + 1))
			return "[\n" + ",\n".join(items) + "\n" + "\t".repeat(indent) + "]"
		TYPE_STRING:
			return "\"%s\"" % str(value).replace("\\", "\\\\").replace("\"", "\\\"")
		TYPE_VECTOR2I:
			return "Vector2i(%d, %d)" % [value.x, value.y]
		TYPE_BOOL:
			return "true" if bool(value) else "false"
		TYPE_INT:
			return str(int(value))
		TYPE_FLOAT:
			return str(float(value))
		TYPE_NIL:
			return "null"
	return var_to_str(value)
