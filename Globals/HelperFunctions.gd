extends Node

const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")

const SceneManagerScript = preload("res://Nodes/Scene Manager/SceneManager.gd")


## Switches scenes through the scene manager when it is in the tree (normal
## game runs). Falls back to a direct scene change when a scene is run
## directly (F6) without the scene manager.
func changeScene(sceneKey: String, context := {}) -> void:
	var sceneManager = sceneManagerNode()
	if sceneManager != null:
		sceneManager.change_scene(sceneKey, context)
		return
	if context.has("location"):
		Locations.currentLocation = context["location"]
	var scenePath: String = SceneManagerScript.SCENES[sceneKey]

	if sceneKey == "pregenerated_location":
		scenePath = scenePath.format({ "location": context.get("location", Locations.currentLocation) })
	elif sceneKey == "wfc_location":
		var locationName: String = context.get("location", Locations.currentLocation)
		scenePath = scenePath.format({ "location": locationName, "file": locationName.replace(" ", "") })
	get_tree().change_scene_to_file(scenePath)


## Scene changes requested by a trigger that fired during a transition (for
## example a cutscene area at a Location spawn) are queued until the active
## transition finishes instead of being dropped. The coroutine lives on this
## autoload, so it survives the triggering scene. Identical queued requests
## coalesce so a spawn trigger and a retry cannot load the scene twice.
var _pendingSceneChangeKey := ""

func changeSceneWhenReady(sceneKey: String, context := {}) -> void:
	var sceneManager = sceneManagerNode()
	if sceneManager == null:
		changeScene(sceneKey, context)
		return
	# Never reload the scene that is already current (a trigger inside a cutscene
	# or a retry must not restart the beat).
	if str(sceneManager.currentSceneKey) == sceneKey:
		return
	# A queued request stays pending through its own load, so a second trigger
	# firing in the same window cannot queue a reload of the incoming scene.
	if _pendingSceneChangeKey == sceneKey:
		return
	if !bool(sceneManager.transitioning):
		_pendingSceneChangeKey = sceneKey
		changeScene(sceneKey, context)
		_pendingSceneChangeKey = ""
		return
	_pendingSceneChangeKey = sceneKey
	while is_instance_valid(sceneManager) and bool(sceneManager.transitioning):
		await sceneManager.get_tree().process_frame
	if _pendingSceneChangeKey != sceneKey:
		return
	if is_instance_valid(sceneManager) and str(sceneManager.currentSceneKey) != sceneKey:
		changeScene(sceneKey, context)
		while is_instance_valid(sceneManager) and bool(sceneManager.transitioning):
			await sceneManager.get_tree().process_frame
	if _pendingSceneChangeKey == sceneKey:
		_pendingSceneChangeKey = ""


## Vendor navigation needs the SceneManager's captured return context (see
## Docs/System Design/Iterative/Location Vendors Implementation.md). Running a vendor
## scene directly (F6) has no way back, so report that instead of loading the
## room without a return path.
func enterVendorRoom(vendorId: String, returnPosition := Vector2.ZERO) -> bool:
	var sceneManager = sceneManagerNode()
	if sceneManager == null or !sceneManager.has_method("enterVendorRoom"):
		push_warning("HelperFunctions: vendor navigation is unsupported without the Scene Manager; enter the room from a Location.")
		return false
	return bool(sceneManager.enterVendorRoom(vendorId, returnPosition))


func openVendor(vendorId: String) -> bool:
	var sceneManager = sceneManagerNode()
	if sceneManager == null or !sceneManager.has_method("openVendor"):
		push_warning("HelperFunctions: vendor menus are unsupported without the Scene Manager.")
		return false
	return bool(sceneManager.openVendor(vendorId))


func exitVendorRoom() -> bool:
	var sceneManager = sceneManagerNode()
	if sceneManager == null or !sceneManager.has_method("exitVendorRoom"):
		push_warning("HelperFunctions: vendor room return is unsupported without the Scene Manager.")
		return false
	return bool(sceneManager.exitVendorRoom())


func sceneManagerNode() -> Node:
	return get_tree().root.get_node_or_null("SceneManager")


func isOutSideTileMap(point: Vector2i, chunkSize: Vector2i) -> bool:
	return !Geometry.isInside(point, chunkSize)

func sortToTurnOrder(a, b) -> bool:
	return int(a.highTailin) > int(b.highTailin)
