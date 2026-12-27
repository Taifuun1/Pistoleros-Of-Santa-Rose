extends Node

## Neutral active-event session owner. Overworld cadence selects content through
## the shared catalog and starts a session here; presentation only receives views.

signal opened(view: Dictionary)
signal view_changed(view: Dictionary)
signal result_refused(view: Dictionary)
signal closed(result: Dictionary)

const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const EventSessionScript = preload("res://Events/EventSession.gd")

var catalog = EventCatalog.new()
var session = EventSessionScript.new()
var zoneCatalog = ZoneCatalogScript.new()
var encounterPools = null
var rng := RandomNumberGenerator.new()
var eventOutcomeResolver = ResolverScript.new()
var encounterLauncher: Callable = Callable()
var sceneChanger: Callable = Callable()
var _runtime_context: Dictionary = {}


func _ready() -> void:
	session.choiceValidator = Callable(self, "validate_choice")
	session.commitHandler = Callable(self, "commit_outcome")
	session.opened.connect(_on_session_opened)
	session.view_changed.connect(_on_session_view_changed)
	session.result_refused.connect(_on_session_result_refused)
	session.closed.connect(_on_session_closed)


func start(request: Dictionary) -> Dictionary:
	if session.isActive():
		return {"success": false, "reason": "session_active", "view": session.getView()}
	_runtime_context = {}
	if request.get("runtime_context", null) is Dictionary:
		_runtime_context = request.runtime_context
	var result: Dictionary = session.start(request)
	if !bool(result.get("success", false)):
		_runtime_context = {}
	return result


func choose(choiceId: String) -> Dictionary:
	return session.choose(choiceId)


func acknowledge() -> Dictionary:
	return session.acknowledge()


func abandonReward() -> Dictionary:
	return session.abandonReward()


func getView() -> Dictionary:
	return session.getView()


func isActive() -> bool:
	return session.isActive()


func isResultHeld() -> bool:
	return session.isResultHeld()


func isCommitting() -> bool:
	return session.isCommitting()


func getState() -> String:
	return session.getState()


func validate_choice(choice: Dictionary, selectMemberTarget := false) -> Dictionary:
	var context := _outcomeContext()
	context["select_member"] = selectMemberTarget
	context["select_outcome"] = selectMemberTarget
	return eventOutcomeResolver.prepare(choice, context)


func resolve_event_direct(
	eventName: String, choice: Dictionary, overrides: Dictionary = {}
) -> Dictionary:
	var context := _outcomeContext()
	for keyValue in overrides:
		context[keyValue] = overrides[keyValue]
	return eventOutcomeResolver.resolve(eventName, {}, choice, context)


func commit_outcome(
	_eventId: String,
	title: String,
	_definition: Dictionary,
	choice: Dictionary,
	prepared: Dictionary
) -> Dictionary:
	var kind := str(prepared.get("kind", ""))
	if kind == "sequence":
		var context := _outcomeContext()
		context["choice_id"] = str(choice.get("id", ""))
		return eventOutcomeResolver.commitSequence(title, prepared, context)
	if kind == "loot" or kind == "resource_loss" or kind == "modifier" or kind == "trade":
		var party = _serviceNode("Party")
		if party == null or !party.has_method("applyEventTransaction"):
			return {"success": false, "reason": "party_unavailable", "kind": kind}
		var transaction = prepared.get("transaction", null)
		if !(transaction is Dictionary):
			return {"success": false, "reason": "invalid_transaction", "kind": kind}
		var applied: Dictionary = party.applyEventTransaction(transaction)
		if !bool(applied.get("success", false)):
			applied["kind"] = kind
			return applied
		return {
			"success": true,
			"reason": "",
			"kind": kind,
			"accepted": applied.get("accepted", []),
			"consumed": applied.get("consumed", []),
			"money": applied.get("money", 0),
			"moneyAfter": applied.get("moneyAfter", 0),
			"granted_modifiers": applied.get("granted_modifiers", []),
			"replaced_modifiers": applied.get("replaced_modifiers", []),
			"request": {},
			"launched": false,
		}
	return eventOutcomeResolver.resolve(title, {}, choice, _outcomeContext())


func cancelActive() -> void:
	session.cancel()
	_runtime_context = {}


func resetForNewGame() -> void:
	session.reset()
	_runtime_context = {}


func _on_session_opened(view: Dictionary) -> void:
	opened.emit(view)


func _on_session_view_changed(view: Dictionary) -> void:
	view_changed.emit(view)


func _on_session_result_refused(view: Dictionary) -> void:
	result_refused.emit(view)


func _on_session_closed(result: Dictionary) -> void:
	_runtime_context = {}
	closed.emit(result)


func _outcomeContext() -> Dictionary:
	var runtime := _runtime_context
	var zoneId := str(runtime.get("zoneId", ""))
	var launch: Callable = runtime.get("launchEncounter", encounterLauncher)
	if !launch.is_valid():
		launch = Callable(self, "_launch_encounter")
	var changeScene: Callable = runtime.get("changeScene", sceneChanger)
	if !changeScene.is_valid():
		changeScene = Callable(self, "_change_event_scene")
	var pools = runtime.get("encounterPools", encounterPools)
	if pools == null:
		pools = EncounterPoolDataScript.new()
		pools.loadProductionPools()
	var localRng = runtime.get("rng", rng)
	return {
		"zoneId": zoneId,
		"zoneCatalog": zoneCatalog,
		"origin": runtime.get("origin", {"sceneKey": "overworld"}),
		"trailState": Locations.exportState(),
		"progression": runtime.get("progression", {}),
		"rng": localRng,
		"encounterPools": pools,
		"launchEncounter": launch,
		"party": _serviceNode("Party"),
		"locations": _serviceNode("Locations"),
		"quests": _serviceNode("Quests"),
		"changeScene": changeScene,
		"source_id": session.getSourceId(),
		"surface": session.getSurface(),
	}


func _launch_encounter(request) -> bool:
	var manager := _sceneManagerNode()
	if manager == null or !manager.has_method("launchShootout"):
		return false
	return bool(manager.launchShootout(request))


func _change_event_scene(scene: Dictionary) -> Dictionary:
	var manager := _sceneManagerNode()
	if manager == null or !manager.has_method("change_scene"):
		return {"success": false, "reason": "scene_unavailable"}
	var sceneKey := str(scene.get("sceneKey", ""))
	if sceneKey == "pregenerated_location":
		var locationId := str(scene.get("location", "")).strip_edges()
		if bool(scene.get("isTown", false)):
			Locations.enterTown(locationId)
		else:
			Locations.enterNonTownLocation(locationId)
		(
			manager
			. change_scene(
				"pregenerated_location",
				{
					"location": locationId,
					"playerPosition": scene.get("playerPosition", Vector2i.ZERO),
				}
			)
		)
		return {"success": true, "reason": ""}
	if sceneKey == "overworld":
		if scene.has("chunk") and scene.has("tile"):
			Overworld.setSpawn(scene.chunk, scene.tile)
		manager.change_scene("overworld")
		return {"success": true, "reason": ""}
	return {"success": false, "reason": "unsupported_scene"}


func _sceneManagerNode() -> Node:
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("SceneManager")


func _serviceNode(nodeName: String) -> Node:
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(nodeName)
