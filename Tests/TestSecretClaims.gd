extends Node

## Scene-run validation for secret reward claims (Docs/System Design/Iterative/Next Steps
## Implementation Plan.md): the service chain runs against the real
## autoloads, and the real Overworld enterLocation handler claims the revealed
## Frontier Cache Map caches in place — the player stays on the Overworld and a
## spent cache refuses a second attempt. Run as TestSecretClaims.tscn.

const OverworldCoordinatesScript = preload("res://Overworld/OverworldCoordinates.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

var failures := 0
var sceneManager: Node
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestSecretClaims")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "secret claims uses the isolated test storage root")
	await _run()
	await _cleanup()
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		printerr("%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	# Fresh domains; a New Game starts Off Trail, which the claim refuses first.
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Locations.resetForNewGame()
	Quests.resetForNewGame()
	Cutscene.resetForNewGame()
	Discovery.resetForNewGame()

	print("--- Trail eligibility comes first ---")
	_check(!Locations.isOnTrail(), "the fresh session is Off Trail")
	var offTrail: Dictionary = Discovery.claimSecretTarget("Snowline Cache")
	_check(!offTrail.success and offTrail.reason == "off_trail", "an Off-Trail claim is refused first")

	print("\n--- An unrevealed cache cannot be claimed ---")
	Locations.enterTown("Lazysprings")
	_check(bool(Locations.startTrail().get("success", false)), "a Trail starts from the Town")
	_check(Locations.isOnTrail(), "the session is On Trail")
	_check(str(Discovery.claimSecretTarget("Snowline Cache").reason) == "not_revealed", "the hidden cache refuses before its map is used")

	print("\n--- The map reveals both caches; a full inventory refuses all-or-nothing ---")
	var catalog = load("res://Data/Items/ItemCatalog.gd").new()
	var mapItem = catalog.makeStackable("frontier_cache_map", 1)
	var added: Dictionary = Party.addItem(mapItem)
	var mapIds: Array = added.get("acceptedInstanceIds", [])
	_check(mapIds.size() == 1, "the reveal map is carried")
	var mapUse: Dictionary = Discovery.useMap(str(mapIds[0]))
	_check(bool(mapUse.get("success", false)), "the map reveals both frontier caches, got %s" % [mapUse])
	_check(mapUse.get("revealedIds", []) == ["Snowline Cache", "Causeway Cache"], "the frontier map reveals both authored cache targets")
	var filler := 0
	while Party.canAddItems([catalog.makeStackable("frontier_cache_map", 1)]) and filler < 40:
		Party.addItem(catalog.makeStackable("frontier_cache_map", 1))
		filler += 1
	_check(!Party.canAddItems([catalog.makeStackable("sapphire", 1)]), "the inventory is full")
	var inventoryBefore: int = Party.inventory.size()
	var refused: Dictionary = Discovery.claimSecretTarget("Snowline Cache")
	_check(!refused.success and refused.reason == "inventory_full", "a full inventory refuses the claim all-or-nothing")
	_check(Party.inventory.size() == inventoryBefore and !Discovery.isClaimed("Snowline Cache"), "the refusal grants nothing and keeps the cache available")

	print("\n--- Freeing space lets the claim grant the authored reward ---")
	Party.inventory.clear()
	var claim: Dictionary = Discovery.claimSecretTarget("Snowline Cache")
	_check(bool(claim.get("success", false)), "the Snowline cache is claimed")
	_check(str(claim.get("reward", "")) == "sapphire" and Discovery.isClaimed("Snowline Cache"), "the one-shot claim is recorded")
	var sapphires = Party.inventory.filter(func(entry): return entry.definitionId == "sapphire")
	_check(sapphires.size() == 1, "exactly one sapphire was granted")
	_check(str(Discovery.claimSecretTarget("Snowline Cache").reason) == "already_claimed", "a second attempt is refused")

	print("\n--- The real Overworld interaction claims and then refuses a spent cache ---")
	var sceneManagerScene = load("res://Nodes/Scene Manager/SceneManager.tscn")
	sceneManager = sceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	sceneManager.change_scene("overworld")
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if sceneManager.currentSceneKey == "overworld" and not sceneManager.transitioning:
			break
	var overworld = sceneManager.get_current_scene()
	_check(overworld != null and overworld.has_method("enterLocation"), "the real Overworld exposes the production interaction handler")
	var player := Node2D.new()
	player.name = "PlayerOverworldActor"
	overworld.add_child(player)
	overworld.enterLocation(player, "Causeway Cache", true, false, "Causeway Cache")
	await get_tree().process_frame
	_check(Discovery.isClaimed("Causeway Cache"), "the real Overworld interaction claims Causeway Cache")
	var emeralds = Party.inventory.filter(func(entry): return entry.definitionId == "emerald")
	_check(emeralds.size() == 1, "the Causeway cache grants exactly one emerald")
	_check(str(Discovery.claimSecretTarget("Causeway Cache").reason) == "already_claimed", "a second Causeway claim is refused")
	overworld.enterLocation(player, "Snowline Cache", true, false, "Snowline Cache")
	await get_tree().process_frame
	_check(Discovery.isClaimed("Snowline Cache"), "the spent Snowline cache stays claimed")
	var sapphiresAfter = Party.inventory.filter(func(entry): return entry.definitionId == "sapphire")
	_check(sapphiresAfter.size() == 1, "the spent Snowline cache grants nothing more")
	_check(sceneManager.currentSceneKey == "overworld", "claiming the frontier caches keeps the player on the Overworld")


func _cleanup() -> void:
	if is_instance_valid(sceneManager) and sceneManager.currentSceneKey == "overworld":
		sceneManager.change_scene("main_menu")
		var deadline := Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			if sceneManager.currentSceneKey == "main_menu":
				break
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	Discovery.resetForNewGame()
	Party.resetForNewGame()
	SaveGame.deleteSave()
	if is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	storage.cleanup()