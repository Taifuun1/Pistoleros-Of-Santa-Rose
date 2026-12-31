extends Node

## Scene-run scoring simulations for the three Bear Hunt minigames: real scenes,
## real score/pelt paths, On-Trail resource conversion, session points and end cleanup.
## Run as TestBearHunt.tscn.

const HuntingScene = preload("res://Minigames/Bear Hunt/Hunting.tscn")
const GatheringScene = preload("res://Minigames/Bear Hunt/Gathering.tscn")
const DodgingScene = preload("res://Minigames/Bear Hunt/Dodging.tscn")

var failures := 0


func _ready() -> void:
	await _testHunting()
	await _testGathering()
	await _testDodging()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _prepareTrail() -> void:
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()


func _testHunting() -> void:
	print("\n--- Bear Hunt: Hunting ---")
	_prepareTrail()
	var pointsBefore: int = int(Locations.minigamePoints["Hunting"])
	var hunting = HuntingScene.instantiate()
	add_child(hunting)
	await get_tree().process_frame
	hunting.set_process(false)
	hunting.set_physics_process(false)

	for index in 3:
		var bear := Area2D.new()
		bear.position = Vector2(60 + index * 20, 80)
		bear.set_meta("is_bear", true)
		hunting.add_child(bear)
		var bullet := Area2D.new()
		bullet.set_meta("is_bullet", true)
		hunting.add_child(bullet)
		hunting._on_bullet_hit(bear, bullet)
	_check(hunting.pelt_count == 3, "three shot bears score three pelts")
	_check(hunting.player_hits == 0 and !hunting.game_over, "bear hits alone do not end the hunt")

	for index in hunting.MAX_PLAYER_HITS:
		var projectile := Area2D.new()
		projectile.set_meta("is_bear_projectile", true)
		hunting.add_child(projectile)
		hunting._on_bullet_hit(hunting.player, projectile)
	_check(hunting.game_over and hunting.player_hits == hunting.MAX_PLAYER_HITS, "the third player hit ends Hunting")
	_check(int(Locations.minigamePoints["Hunting"]) == pointsBefore + 3, "Hunting adds its pelt count to session points")
	_check(bool(hunting._lastConversionResult.get("success", false)), "Hunting converts its pelts On Trail")
	_check(Party.getResourceQuantity("pelt") == 3, "Hunting grants three pelts once")
	await get_tree().create_timer(2.2).timeout
	_check(!is_instance_valid(hunting), "Hunting frees itself after the result delay")


func _testGathering() -> void:
	print("\n--- Bear Hunt: Gathering ---")
	_prepareTrail()
	var pointsBefore: int = int(Locations.minigamePoints["Gathering"])
	var gathering = GatheringScene.instantiate()
	add_child(gathering)
	await get_tree().process_frame
	gathering.set_process(false)
	gathering.set_physics_process(false)

	var peltLoot := _loot_item(gathering, "pelt")
	gathering._on_loot_collected(gathering.player, peltLoot)
	var otherLoot := _loot_item(gathering, "")
	gathering._on_loot_collected(gathering.player, otherLoot)
	_check(gathering.score == 2 and gathering._pelt_count == 1, "Gathering scores every pickup and counts pelt loot")

	var enemy := Area2D.new()
	enemy.set_meta("enemy_type", "bear")
	gathering.add_child(enemy)
	gathering._on_enemy_touched(gathering.player, enemy)
	_check(gathering.game_over, "an enemy catch ends Gathering")
	_check(int(Locations.minigamePoints["Gathering"]) == pointsBefore + 2, "Gathering adds its score to session points")
	_check(bool(gathering._lastConversionResult.get("success", false)), "Gathering converts its pelts On Trail")
	_check(Party.getResourceQuantity("pelt") == 1, "Gathering grants only the pelt-loot units")
	await get_tree().create_timer(2.2).timeout
	_check(!is_instance_valid(gathering), "Gathering frees itself after the result delay")


func _loot_item(gathering, resourceId: String) -> Area2D:
	var item := Area2D.new()
	item.position = Vector2(48, 48)
	item.set_meta("is_loot", true)
	item.set_meta("resource_id", resourceId)
	gathering.add_child(item)
	gathering.loot.append(item)
	return item


func _testDodging() -> void:
	print("\n--- Bear Hunt: Dodging ---")
	_prepareTrail()
	var pointsBefore: int = int(Locations.minigamePoints["Dodging"])
	var dodging = DodgingScene.instantiate()
	add_child(dodging)
	await get_tree().process_frame
	dodging.set_process(false)
	dodging.set_physics_process(false)

	for index in 2:
		var collectible := Area2D.new()
		collectible.position = Vector2(80 + index * 20, 60)
		dodging.add_child(collectible)
		dodging._collect_pelt(collectible)
	_check(dodging.score == dodging.COLLECTIBLE_POINTS * 2 and dodging._pelt_count == 2, "Dodging awards points and pelts per collectible")

	var bonusMinimum := 2
	var bonusMaximum := 5
	var scoreBeforeHit: int = dodging.score
	var projectile := Area2D.new()
	projectile.set_meta("is_projectile", true)
	dodging.add_child(projectile)
	dodging._on_area_entered(projectile)
	var appliedScore := int(Locations.minigamePoints["Dodging"]) - pointsBefore
	_check(dodging.game_over, "a projectile hit ends Dodging")
	_check(appliedScore >= maxi(scoreBeforeHit + bonusMinimum, 2) and appliedScore <= maxi(scoreBeforeHit + bonusMaximum, 2), "Dodging adds its collected score plus a hit bonus in the authored 2..5 range, got %d" % appliedScore)
	_check(bool(dodging._lastConversionResult.get("success", false)), "Dodging converts its pelts On Trail")
	_check(Party.getResourceQuantity("pelt") == 2, "Dodging grants its collected pelt count")
	await get_tree().create_timer(2.2).timeout
	_check(!is_instance_valid(dodging), "Dodging frees itself after the result delay")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)