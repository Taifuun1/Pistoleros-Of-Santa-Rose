extends Node

const SceneReferences = preload("res://Globals/SceneReferences.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")

## Overworld event cadence and canonical Overworld pool selection.
## Active event state, steps and terminal dispatch belong to the Events autoload.

signal event_triggered(event_name: String, event_data: Dictionary)
signal event_resolved(event_name: String, choice: Dictionary, resolution: Dictionary)

const GENERIC_EVENT_FILE := EventCatalog.OVERWORLD_GENERIC_FILE
const ZONE_EVENT_FILES: Dictionary = EventCatalog.OVERWORLD_ZONE_FILES
const MINIMUM_DISTANCE_BEFORE_ROLLS: float = 1200.0
const DISTANCE_BETWEEN_ROLLS: float = 600.0
const EVENT_CHANCE_PER_ROLL: float = 0.15

var distance_since_last_event: float = 0.0
var _next_roll_distance: float = MINIMUM_DISTANCE_BEFORE_ROLLS
var event_active: bool:
	get:
		var service = _events()
		return service != null and service.isActive()
var rng := RandomNumberGenerator.new()
var zoneCatalog = ZoneCatalogScript.new()
var encounterPools = null
## Compatibility seams for the direct outcome wrapper and deterministic tests.
var encounterLauncher: Callable = Callable()
var sceneChanger: Callable = Callable()
var overworldProvider: Node = null
var suppliesProvider: Node = null


func _ready() -> void:
	rng.randomize()


func add_distance(delta_distance) -> void:
	var raw_distance := 0.0
	var movement_delta = null
	if delta_distance is Vector2:
		var delta: Vector2 = delta_distance
		if !is_finite(delta.x) or !is_finite(delta.y):
			return
		movement_delta = delta
		raw_distance = delta.length()
	else:
		if typeof(delta_distance) != TYPE_FLOAT and typeof(delta_distance) != TYPE_INT:
			return
		raw_distance = float(delta_distance)
	if !is_finite(raw_distance) or raw_distance <= 0.0:
		return
	if is_inside_tree() and get_tree().paused:
		return
	if !Locations.isOnTrail() or event_active:
		return
	if movement_delta != null:
		var supplies = _supplies()
		if supplies != null and supplies.has_method("onActualDistance"):
			supplies.onActualDistance(movement_delta)
	distance_since_last_event += raw_distance
	while distance_since_last_event >= _next_roll_distance:
		_next_roll_distance += DISTANCE_BETWEEN_ROLLS
		if rng.randf() < EVENT_CHANCE_PER_ROLL:
			if _trigger_random_event():
				_reset_cadence()
				return


func on_event_closed() -> void:
	var service = _events()
	if service != null:
		service.resetForNewGame()


func get_zone_for_chunk(chunk: Vector2i) -> String:
	return zoneCatalog.zoneForChunk(chunk)


func get_event_pool_for_zone(zoneId: String) -> Dictionary:
	var service = _events()
	if service == null:
		return {}
	return service.catalog.getPool("overworld", zoneId)


func can_resolve_choice(choice: Dictionary) -> Dictionary:
	var service = _events()
	if service == null:
		return { "success": false, "reason": "events_unavailable" }
	return service.validate_choice(choice)


func resolve_event_choice(event_name: String, _event_data: Dictionary, choice: Dictionary) -> Dictionary:
	var service = _events()
	if service == null:
		return { "success": false, "reason": "events_unavailable" }
	var overrides := {
		"zoneId": get_zone_for_chunk(_current_chunk()),
		"rng": rng,
		"encounterPools": _encounterPools(),
	}
	if encounterLauncher.is_valid():
		overrides["launchEncounter"] = encounterLauncher
	if sceneChanger.is_valid():
		overrides["changeScene"] = sceneChanger
	var resolution: Dictionary = service.resolve_event_direct(event_name, choice, overrides)
	event_resolved.emit(event_name, choice, resolution)
	return resolution


func resetEventState() -> void:
	_reset_cadence()
	var service = _events()
	if service != null:
		service.resetForNewGame()


func _reset_cadence() -> void:
	distance_since_last_event = 0.0
	_next_roll_distance = MINIMUM_DISTANCE_BEFORE_ROLLS


func resetForNewGame() -> void:
	resetEventState()


func _trigger_random_event() -> bool:
	var service = _events()
	if service == null:
		return false
	var current_chunk := _current_chunk()
	var zoneId := get_zone_for_chunk(current_chunk)
	var pool: Dictionary = service.catalog.getPool("overworld", zoneId)
	if pool.is_empty():
		return false
	var ids := pool.keys()
	ids.sort()
	var totalWeight := 0
	for eventId in ids:
		totalWeight += int((pool[eventId] as Dictionary).get("weight", 1))
	if totalWeight <= 0:
		return false
	var roll := rng.randi_range(1, totalWeight)
	var chosenId := ""
	for eventId in ids:
		roll -= int((pool[eventId] as Dictionary).get("weight", 1))
		if roll <= 0:
			chosenId = str(eventId)
			break
	if chosenId == "" or !pool.has(chosenId):
		return false
	var definition: Dictionary = pool[chosenId]
	var result: Dictionary = service.start({
		"surface": "overworld",
		"event_id": chosenId,
		"zone_id": zoneId,
		"source_id": "overworld:%s" % chosenId,
		"origin": { "sceneKey": "overworld" },
		"definition": definition,
		"runtime_context": {
			"zoneId": zoneId,
			"origin": { "sceneKey": "overworld" },
			"rng": rng,
			"encounterPools": _encounterPools(),
		},
	})
	if !bool(result.get("success", false)):
		return false
	event_triggered.emit(str(definition.get("title", chosenId)), definition)
	return true


func _events():
	return get_tree().root.get_node_or_null("Events") if is_inside_tree() else null


func _supplies():
	if suppliesProvider != null and is_instance_valid(suppliesProvider):
		return suppliesProvider
	return get_tree().root.get_node_or_null("Supplies") if is_inside_tree() else null


func _current_chunk() -> Vector2i:
	var overworld_node := _overworldNode()
	if overworld_node != null and overworld_node.has_node("Actors/PlayerOverworldActor") and overworld_node.has_method("local_to_map"):
		var player = overworld_node.get_node("Actors/PlayerOverworldActor")
		return overworld_node.local_to_map(player.position)
	return Overworld.spawnChunk


func _overworldNode() -> Node:
	if overworldProvider != null and is_instance_valid(overworldProvider):
		return overworldProvider
	var manager = _sceneManagerNode()
	if manager != null and manager.has_method("get_current_scene") and str(manager.get("currentSceneKey")) == "overworld":
		return manager.get_current_scene()
	var current := SceneReferences.gameplayScene(get_tree())
	if current != null and current.has_node("Actors/PlayerOverworldActor"):
		return current
	return null


func _sceneManagerNode() -> Node:
	return get_tree().root.get_node_or_null("SceneManager")


func _encounterPools():
	if encounterPools == null:
		encounterPools = EncounterPoolDataScript.new()
		encounterPools.loadProductionPools()
	return encounterPools
