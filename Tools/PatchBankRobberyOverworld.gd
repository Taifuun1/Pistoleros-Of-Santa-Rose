extends SceneTree

## One-off Overworld patch for the Bank Robbery Locations (B3.4/B3.8/B3.10):
## attaches the chunk data scripts, paints the entrance props into the chunk
## scenes and adds the Lazysprings arrival trigger.
##
##   godot --headless --path . --script res://Tools/PatchBankRobberyOverworld.gd

const CHUNK_DIR := "res://Overworld/Overworld Chunks/"
## Entrance prop: source 0, atlas (0, 0), painted at chunk-local tile (4, 4).
const PROP_TILE := Vector2i(4, 4)

const SNAKEFLATS_SCRIPT := """extends Node2D

var locations = {
	"Snakeflats": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"pregenerated": true
	}
}
"""

const RANCH_SCRIPT := """extends Node2D

var locations = {
	"Texas Freedom Ranch": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"encounter": {
			"questId": "bank_robbery",
			"objectiveId": "get_horses_from_texas_freedom",
			"encounterPath": "res://Data/Shootout/Encounters/TexasFreedomStandoff.gd",
			"zoneId": "wild_west"
		},
		"entryBeats": [
			{ "arc": "Bank Robbery", "name": "Texas Freedom Ranch" }
		]
	}
}

var triggers = {
	"Ranch After Fight": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"cutscene": "Texas Freedom Fight End",
		"arc": "Bank Robbery",
		"requiresCutscene": "Texas Freedom Ranch",
		"requiresObjectiveCompleted": "bank_robbery:get_horses_from_texas_freedom"
	}
}

var spawnPoints = {
	"Fluffy Rabbit": {
		"type": "Animals",
		"tiles": PackedVector2Array([
			Vector2i(1, 1)
		]),
		"chance": 100,
		"maximum": 3
	}
}
"""

const ARRIVAL_TRIGGER := """
var triggers = {
	"Bank Robbery Arrival": {
		"tiles": PackedVector2Array([
			Vector2i(22, 39)
		]),
		"cutscene": "Arrival to Lazysprings",
		"arc": "Bank Robbery",
		"requiresQuestCompleted": "pistoleros_regroup"
	}
}
"""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_write_script("9#17", SNAKEFLATS_SCRIPT)
	_write_script("8#16", RANCH_SCRIPT)
	_attach_script(Vector2i(9, 17))
	_attach_script(Vector2i(8, 16))
	_paint_prop(Vector2i(9, 17))
	_paint_prop(Vector2i(8, 16))
	_add_arrival_trigger()
	print("Overworld patched for Bank Robbery.")
	quit()


func _write_script(chunkName: String, text: String) -> void:
	var path := CHUNK_DIR + "#%s.gd" % chunkName
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## The chunk scene root needs the data script attached for the reader to see it.
func _attach_script(chunk: Vector2i) -> void:
	var scenePath := "%s#%d#%d.tscn" % [CHUNK_DIR, chunk.x, chunk.y]
	var scriptPath := "%s#%d#%d.gd" % [CHUNK_DIR, chunk.x, chunk.y]
	var text := FileAccess.get_file_as_string(scenePath)
	if text.contains(scriptPath):
		return
	var marker := "[node name=\"#%d#%d\" type=\"Node2D\"]" % [chunk.x, chunk.y]
	var ext := "[ext_resource type=\"Script\" path=\"%s\" id=\"1_chunkdata\"]\n" % scriptPath
	text = text.replace(marker, marker + "\nscript = ExtResource(\"1_chunkdata\")")
	var lastResource := text.rfind("[ext_resource")
	if lastResource >= 0:
		var resourceEnd := text.find("\n", lastResource)
		text = text.substr(0, resourceEnd + 1) + ext + text.substr(resourceEnd + 1)
	else:
		var headerEnd := text.find("\n")
		text = text.substr(0, headerEnd + 1) + ext + text.substr(headerEnd + 1)
	text = _bump_load_steps(text)
	_write(scenePath, text)


func _bump_load_steps(text: String) -> String:
	var marker := "load_steps="
	var start := text.find(marker)
	if start < 0:
		return text
	var valueStart := start + marker.length()
	var valueEnd := text.find(" ", valueStart)
	if valueEnd < 0:
		return text
	var steps := int(text.substr(valueStart, valueEnd - valueStart))
	return text.substr(0, valueStart) + str(steps + 1) + text.substr(valueEnd)


## Appends the entrance prop record to the chunk template's baked tile data.
func _paint_prop(chunk: Vector2i) -> void:
	var scenePath := "%s#%d#%d.tscn" % [CHUNK_DIR, chunk.x, chunk.y]
	var text := FileAccess.get_file_as_string(scenePath)
	var marker := "layer_0/tile_data = PackedInt32Array("
	var start := text.find(marker)
	if start < 0:
		push_error("PatchBankRobberyOverworld: no tile data in " + scenePath)
		return
	var open := start + marker.length()
	var close := text.find(")", open)
	var packedCoords := (PROP_TILE.x + 1) | ((PROP_TILE.y + 1) << 16)
	var record := "%d, 0, 0" % packedCoords
	var body := text.substr(open, close - open).strip_edges()
	var replacement := record if body.is_empty() else body + ", " + record
	text = text.substr(0, open) + replacement + text.substr(close)
	_write(scenePath, text)


func _add_arrival_trigger() -> void:
	var path := CHUNK_DIR + "#8#17.gd"
	var text := FileAccess.get_file_as_string(path)
	if text.contains("Bank Robbery Arrival"):
		return
	_write(path, text.rstrip("\n") + "\n" + ARRIVAL_TRIGGER)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PatchBankRobberyOverworld: cannot write " + path)
		return
	file.store_string(text)
	file.close()
