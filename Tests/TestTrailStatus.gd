extends Node

## Scene-owned persistent Trail indicator. Verifies the real Locations signal,
## visibility contract and icon asset with the project autoloads present.
## Run as TestTrailStatus.tscn.

const LocationsScript = preload("res://Globals/Locations.gd")
const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")

var failures := 0


func _ready() -> void:
	await _testSceneManagerOwnedIndicator()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _testSceneManagerOwnedIndicator() -> void:
	print("--- Persistent Trail indicator ---")
	var locations = LocationsScript.new()
	var sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	var layer = sceneManager.get_node_or_null("TrailStatusLayer")
	var indicator = sceneManager.get_node_or_null("TrailStatusLayer/TrailStatusIndicator")
	_check(layer != null and layer.layer == 4, "SceneManager owns a persistent layer below the Journal")
	_check(indicator != null, "SceneManager instantiates the Trail indicator")
	if indicator == null:
		locations.free()
		sceneManager.queue_free()
		await get_tree().process_frame
		return
	_check(indicator.theme != null and indicator.theme.resource_path == "res://Assets/UI/UI.tres", "the Trail indicator uses the project UI theme")
	indicator.bindLocations(locations)
	_check(!indicator.visible, "the indicator starts hidden Off Trail")
	locations.enterTown("Lazysprings")
	var started: Dictionary = locations.startTrail()
	await get_tree().process_frame
	_check(started.get("success", false), "the fixture starts a Trail")
	_check(indicator.visible, "the departure signal shows the indicator")
	var icon = indicator.get_node_or_null("MarginContainer/Content/Icon")
	_check(icon != null and icon.texture != null and icon.texture.resource_path == "res://Assets/Icons/OnTrailIcon.png", "the indicator uses OnTrailIcon.png")
	var label = indicator.get_node_or_null("MarginContainer/Content/Label")
	_check(label != null and label.text == "On Trail", "the visible indicator reads On Trail")
	locations.enterNonTownLocation("Clearwater Grove")
	await get_tree().process_frame
	_check(indicator.visible, "non-town entry preserves the On Trail indicator")
	locations.enterTown("Lazysprings")
	await get_tree().process_frame
	_check(!indicator.visible, "Town entry hides the indicator after the Trail ends")
	indicator.bindLocations(null)
	_check(!indicator.visible, "removing the provider cannot leave a stale indicator")
	locations.free()
	sceneManager.queue_free()
	await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
