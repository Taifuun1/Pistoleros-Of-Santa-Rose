extends RefCounted

## Authored Clearwater Grove expedition plan
## (Docs/System Design/Iterative/Generated Location Polish.md §5.5, §15 B3.5b).
##
## One shared scene, one shared WFC input set and one shared Clearwater Grove
## expedition definition extending Clearwater Grove's production configuration
## and layout serve all three Locations. The Journal presents every expedition
## Location as Clearwater Grove without numbering. A Lazysprings departure
## rolls a fresh persisted seed and samples the authored Overworld anchors
## without replacement, so descriptors stay deterministic for that seed while
## never entering the map manifest.

const SCENE_PATH := "res://Location/Location Generation/Clearwater Grove Expedition/ClearwaterGroveExpedition.tscn"
const INPUT_SET_ID := "Clearwater Grove"
const DISPLAY_NAME := "Clearwater Grove"
const DEFINITION_PATH := "res://Data/Location Generation/%s.gd"
const QUEST_ID := "bank_robbery"
const OBJECTIVE_ID := "raise_robbery_funds"
const LOCATION_COUNT := 3

## Production anchors in the chunks surrounding Lazysprings (chunk 8#17):
## north 8#16, south 8#18 and east 9#17, each near the border shared with the
## town's chunk. None shares the town chunk or another static Location's tiles.
const ANCHORS := [
	{ "chunk": Vector2i(7, 17), "tile": Vector2i(30, 38) },
	{ "chunk": Vector2i(7, 18), "tile": Vector2i(52, 40) },
	{ "chunk": Vector2i(7, 19), "tile": Vector2i(58, 10) },
	{ "chunk": Vector2i(8, 16), "tile": Vector2i(28, 8) },
	{ "chunk": Vector2i(8, 16), "tile": Vector2i(1, 40) },
	{ "chunk": Vector2i(8, 18), "tile": Vector2i(46, 30) },
	{ "chunk": Vector2i(8, 18), "tile": Vector2i(28, 56) },
	{ "chunk": Vector2i(9, 16), "tile": Vector2i(4, 62) },
	{ "chunk": Vector2i(9, 17), "tile": Vector2i(12, 50) },
	{ "chunk": Vector2i(9, 18), "tile": Vector2i(10, 15) },
]
const DEFINITION_ID := "ClearwaterGroveExpedition"


## Unique internal id for one simultaneous expedition Location; user-facing
## surfaces display DISPLAY_NAME without the index.
static func locationIdForIndex(index: int) -> String:
	return "ClearwaterGroveExpedition%d" % (index + 1)


## Deterministic descriptor set for one expedition seed: every authored id gets
## one distinct anchor. The seed itself is rolled per departure and persisted
## with the active expedition so save/Continue reproduces the same set.
static func buildDescriptors(seedValue: int) -> Array:
	var anchors := ANCHORS.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seedValue, "clearwater_grove_expedition_anchors"])
	for index in range(anchors.size() - 1, 0, -1):
		var swapIndex := rng.randi() % (index + 1)
		var held = anchors[index]
		anchors[index] = anchors[swapIndex]
		anchors[swapIndex] = held
	var descriptors := []
	for index in LOCATION_COUNT:
		var locationId := locationIdForIndex(index)
		descriptors.append({
			"location_id": locationId,
			"definition_id": DEFINITION_ID,
			"input_set_id": INPUT_SET_ID,
			"session_id": "expedition:%d:%s" % [seedValue, locationId.to_lower().replace(" ", "_")],
			"anchor_chunk": anchors[index].chunk,
			"anchor_tile": anchors[index].tile,
			"scene_path": SCENE_PATH,
		})
	return descriptors


## Structural preflight for a descriptor set, used before a Trail starts.
static func validateDescriptors(descriptors) -> Dictionary:
	if !(descriptors is Array) or (descriptors as Array).size() != LOCATION_COUNT:
		return { "success": false, "reason": "invalid_descriptors" }
	var ids := {}
	var anchors := {}
	var sceneChecked := false
	for value in descriptors:
		if !(value is Dictionary):
			return { "success": false, "reason": "invalid_descriptors" }
		var descriptor: Dictionary = value
		var locationId := str(descriptor.get("location_id", "")).strip_edges()
		var definitionId := str(descriptor.get("definition_id", "")).strip_edges()
		var inputSetId := str(descriptor.get("input_set_id", "")).strip_edges()
		var sessionId := str(descriptor.get("session_id", "")).strip_edges()
		var scenePath := str(descriptor.get("scene_path", "")).strip_edges()
		var chunk = descriptor.get("anchor_chunk", null)
		var tile = descriptor.get("anchor_tile", null)
		if locationId.is_empty() or definitionId.is_empty() or inputSetId.is_empty() or sessionId.is_empty() or scenePath.is_empty():
			return { "success": false, "reason": "invalid_descriptor" }
		if typeof(chunk) != TYPE_VECTOR2I or typeof(tile) != TYPE_VECTOR2I:
			return { "success": false, "reason": "invalid_anchor" }
		if ids.has(locationId) or anchors.has(_anchorKey(chunk, tile)):
			return { "success": false, "reason": "duplicate_descriptor" }
		if inputSetId != INPUT_SET_ID:
			return { "success": false, "reason": "invalid_input_set" }
		if !_definitionExists(definitionId):
			return { "success": false, "reason": "missing_definition" }
		ids[locationId] = true
		anchors[_anchorKey(chunk, tile)] = true
		if !sceneChecked:
			if !ResourceLoader.exists(scenePath):
				return { "success": false, "reason": "missing_scene" }
			sceneChecked = true
	return { "success": true, "reason": "" }


static func _anchorKey(chunk, tile) -> String:
	return "%s|%s" % [str(chunk), str(tile)]


static func _definitionExists(definitionId: String) -> bool:
	var path := DEFINITION_PATH % definitionId
	if !ResourceLoader.exists(path):
		return false
	var definition = load(path).new()
	var variables = definition.get("generationVariables")
	var chunkSize = variables.get("chunkSize", null) if variables is Dictionary else null
	var valid: bool = (
		variables is Dictionary
		and chunkSize is Vector2i
		and chunkSize.x > 0
		and chunkSize.y > 0
		and str(variables.get("inputSetId", "")) == INPUT_SET_ID
		and str(variables.get("definitionId", "")) == definitionId
	)
	if definition is Node:
		definition.free()
	return valid
