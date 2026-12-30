extends Node

## Scene-run validation for the multi-target pipeline (Docs/System Design/
## Shootout/Positions and Targeting.md) against the real Shootout scene and its
## real actors/managers. Run as TestMultiTargetFlow.tscn.

const ShootoutScene = preload("res://Shootout/Shootout.tscn")
const DamageNumberScene = preload("res://Nodes/Damage Number/DamageNumber.tscn")
const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")

var failures := 0


func _ready() -> void:
	await _run()
	_shutdown_audio()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(failures)


func _shutdown_audio() -> void:
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()


func _run() -> void:
	print("\n--- Real scene: multi-target target set ---")
	Party.resetForNewGame()
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		Party.recruitMember(memberKey)
	var shootout = ShootoutScene.instantiate()
	add_child(shootout)
	# Stop the default encounter's pending turn so only staged checks resolve.
	shootout.pendingResolution = false
	shootout.animationSequencer.clearActingCompletion()
	shootout.animationSequencer.steps.clear()
	shootout.animationSequencer.running = false
	shootout.focusManager.endAct()
	await get_tree().process_frame

	var players = shootout.turnManager.shootoutActors.get("player team", {}).keys()
	var enemies = shootout.turnManager.shootoutActors.get("enemy team", {}).keys()
	_check(players.size() >= 3 and enemies.size() >= 3, "the real scene provides three fighters per side")
	if players.size() < 3 or enemies.size() < 3:
		shootout.queue_free()
		return

	# Damage numbers are world-space popups but must sit above the focused actor
	# roots (which rise to z=1/2 during an act), never behind the fighters.
	var damageNumber = DamageNumberScene.instantiate()
	shootout.add_child(damageNumber)
	_check(damageNumber.z_index > 2, "damage numbers render above focused actors")
	damageNumber.queue_free()

	var globals = get_node("/root/Shootout")
	var originalItems = globals.itemsData
	var originalMoves = globals.movesData
	globals.itemsData = globals.itemsData.duplicate(true)
	globals.movesData = globals.movesData.duplicate(true)
	globals.itemsData["multiHeal"] = {
		"name": "multiHeal", "side": "player", "baseAmount": 5,
		"positions": { "type": "multi", "targets": { "columns": [1, 2, 3, 4] } },
	}
	globals.movesData["multiStrike"] = {
		"name": "multiStrike", "category": "attack_ability", "baseAmount": 3, "side": "enemy",
		"positions": { "type": "multi", "targets": { "columns": [1, 2, 3, 4] } },
	}

	var healer = shootout.getActor(str(players[0]))
	var allyA = shootout.getActor(str(players[1]))
	var allyB = shootout.getActor(str(players[2]))
	var hoveredActor = shootout.getActor(str(players[0]))
	var hoveredSprite = hoveredActor.getHoverSprite()
	shootout._on_turn_order_actor_hovered(hoveredActor.name)
	_check(shootout.hoveredActorName == hoveredActor.name and hoveredSprite.material != null, "turn-order hover outlines the matching field actor")
	shootout._on_turn_order_actor_unhovered(hoveredActor.name)
	_check(shootout.hoveredActorName == "" and hoveredSprite.material == null, "turn-order exit clears the matching field actor outline")
	allyA.hp = maxi(1, allyA.hp - 10)
	allyB.hp = maxi(1, allyB.hp - 10)
	var allyAHpBefore = allyA.hp
	var allyBHpBefore = allyB.hp
	healer.items = ["multiHeal"]
	healer.beltReservations = [{ "instanceId": "test_heal", "combatId": "multiHeal", "quantity": 2 }]
	var consumedBefore = shootout.consumedBeltItems.size()
	var healed = shootout.resolveActTargetSet("Items", "multiHeal", healer, [allyA, allyB])
	_check(healed.size() == 2, "the real pipeline resolves both multi-heal targets")
	_check(allyA.hp == allyAHpBefore + 5 and allyB.hp == allyBHpBefore + 5, "both allies receive the multi-heal")
	_check(shootout.consumedBeltItems.size() == consumedBefore + 1, "the multi-heal consumes exactly one belt entry")
	_check(healer.beltReservations[0].quantity == 1, "the reservation is spent once for the whole set")

	# Armed multi acts preview the complete legal set on the field; clicking any
	# one of those anchors confirms the whole set.
	var previewTurnOrder = shootout.turnManager.turnOrder.duplicate()
	shootout.turnManager.turnOrder = [str(players[0])]
	shootout.playerHasControl = true
	shootout.selectedAct = { "type": "Items", "name": "multiHeal" }
	shootout._refreshTargetHighlights()
	var previewNames = players
	var tinted = 0
	var marked = 0
	for previewName in previewNames:
		var actor = shootout.getActor(str(previewName))
		if actor != null and actor.getAnimations() != null and actor.getAnimations().modulate.is_equal_approx(shootout.TARGET_TINT):
			tinted += 1
		if actor != null and actor.get_node_or_null("Highlight") != null and actor.get_node("Highlight").visible:
			marked += 1
			_check(actor.get_node("Highlight").z_index < 0, "target markers draw behind the fighter body")
	_check(tinted == players.size(), "the armed multi act previews every legal ally target, got %d of %d" % [tinted, players.size()])
	_check(marked == players.size(), "armed targets also get the distinct target highlight marker, got %d of %d" % [marked, players.size()])
	shootout.selectedAct = null
	shootout._clearTargetHighlights()
	for previewName in previewNames:
		var actor = shootout.getActor(str(previewName))
		if actor != null:
			_check(!actor.get_node("Highlight").visible, "clearing the armed act hides its target marker")
			_check(actor.get_node("Highlight").z_index == 0, "clearing the armed act restores marker depth")
	shootout.turnManager.turnOrder = previewTurnOrder
	shootout.playerHasControl = false

	# Taunt redirect per protected position: the enemy tank appears twice when a
	# player act targets two protected enemy columns.
	var tank = shootout.getActor(str(enemies[0]))
	var protectedA = shootout.getActor(str(enemies[1]))
	var protectedB = shootout.getActor(str(enemies[2]))
	var tankHpBefore = tank.hp
	shootout.effectManager.applyEffect(tank.name, {
		"op": "apply_effect", "effect": "taunt",
		"positions": [shootout.turnManager.getActorPosition(protectedA.name), shootout.turnManager.getActorPosition(protectedB.name)],
		"rounds": 2,
	}, tank.name)
	var redirectedPreview = shootout.actionResolver.previewMoveDamage("multiStrike", healer, tank)
	var expectedPerHit = int(redirectedPreview.damage)
	var redirected = shootout.resolveActTargetSet("Moves", "multiStrike", healer, [protectedA, protectedB])
	_check(redirected.size() == 2 and redirected[0] == tank and redirected[1] == tank, "both protected positions redirect to the taunt caster")
	_check(tank.hp == tankHpBefore - expectedPerHit * 2, "the taunt caster takes one resolved hit per protected position, got %d" % (tankHpBefore - tank.hp))

	# A whole multi attack resolves with one Cylinder advance.
	shootout.effectManager.cleanse(tank.name, "taunt", 99)
	shootout.cylinderManager.cylinders[healer.name] = {
		"cylinder": [2, 2, 2], "chamberIndex": 0, "characterMagazine": [],
		"classMagazine": [], "weaponMagazine": [], "modifier": null,
	}
	# Make the healer the current actor so the resolver's own refresh path is
	# what updates the UI.
	var originalTurnOrder = shootout.turnManager.turnOrder.duplicate()
	shootout.turnManager.turnOrder = [healer.name]
	var protectedAHpBefore = protectedA.hp
	var protectedBHpBefore = protectedB.hp
	var expectedA = int(shootout.actionResolver.previewMoveDamage("multiStrike", healer, protectedA).damage)
	var expectedB = int(shootout.actionResolver.previewMoveDamage("multiStrike", healer, protectedB).damage)
	var struck = shootout.resolveActTargetSet("Moves", "multiStrike", healer, [protectedA, protectedB])
	_check(struck.size() == 2, "the real pipeline resolves both multi-attack targets")
	_check(protectedA.hp == protectedAHpBefore - expectedA and protectedB.hp == protectedBHpBefore - expectedB, "both targets take their previewed weapon-pipeline damage")
	_check(shootout.cylinderManager.getChamberIndex(healer.name) == 1, "the whole multi attack advances the Cylinder once")

	# U9: the UI refresh follows the Cylinder advance, so the current-Chamber
	# underline moves without waiting for another turn-start snapshot.
	var playerMagazine = shootout.ui.get_node("MarginContainer/VBoxContainer/GridContainer/PanelContainer/MarginContainer/VBoxContainer/VBoxContainer/HBoxContainer2/MagazineContainer/Magazine")
	_check(playerMagazine.get_child(1).get_node("CylinderLine").texture != null, "the current-Chamber line updates after a shot")
	_check(playerMagazine.get_child(0).get_node("CylinderLine").texture == null, "the previous Chamber loses its line")
	shootout.turnManager.turnOrder = originalTurnOrder

	# A dead-only set charges nothing: no belt use and no Cylinder advance.
	allyA.hp = 0
	var itemsBefore = healer.items.size()
	var chamberBefore = shootout.cylinderManager.getChamberIndex(healer.name)
	var empty = shootout.resolveActTargetSet("Items", "multiHeal", healer, [allyA])
	_check(empty.is_empty() and healer.items.size() == itemsBefore, "an empty/dead target set consumes no item")
	_check(shootout.cylinderManager.getChamberIndex(healer.name) == chamberBefore, "an empty target set advances no Cylinder")

	# Effect stat modifiers make the resolved and displayed values agree.
	var displayBase = int(allyB.stats.highTailin)
	shootout.effectManager.applyEffect(allyB.name, { "op": "apply_effect", "effect": "stat_modifier", "stat": "highTailin", "amount": 2, "turns": 2 }, healer.name)
	_check(shootout.getModifiedStat(allyB, "highTailin", displayBase) == displayBase + 2, "the shared helper returns the effect-modified stat")
	var payload = shootout.actorStatsPayload(allyB)
	_check(int(payload[1].get("HighTailin", 0)) == displayBase + 2, "the stats panel shows the effect-modified stat")

	# Phase 1: production Party and direct-enemy reads use the shared derived-stat query.
	var healerClass = shootout.cylinderManager.classesData.get(healer.characterClass, {})
	var healerSix = shootout.getCombatStat(healer, "sixShootin")
	var healerTaffyin = shootout.getCombatStat(healer, "taffyin")
	_check(shootout.getCombatStat(healer, "damage.lead.revolver") == maxi(0, floori(float(healerSix) / 2.0)), "production Party Lead derives from modified Six Shootin'")
	_check(shootout.getCombatStat(healer, "style") == int(healer.stats.defense.style) + floori(float(healerTaffyin) / 2.0), "production Party Style derives from modified Taffyin'")
	_check(shootout.getCombatStat(healer, "sand") == int(healer.stats.defense.sand) + int(healerClass.get("defense", {}).get("sand", 0)), "production Party Sand includes class Sand once")
	var healerExplosive = int(healer.stats.damage.explosive.shrapnel) + int(healerClass.get("explosiveBase", 0))
	_check(shootout.getCombatStat(healer, "damage.explosive.shrapnel") == maxi(0, healerExplosive), "production Party Explosive includes class base once")
	var enemyClass = shootout.cylinderManager.classesData.get(tank.characterClass, {})
	var enemySand = int(tank.stats.defense.sand) + int(enemyClass.get("defense", {}).get("sand", 0))
	_check(shootout.getCombatStat(tank, "sand") == enemySand, "production direct enemy Sand includes class Sand once")
	var enemyStyle = int(tank.stats.defense.style) + floori(float(shootout.getCombatStat(tank, "taffyin")) / 2.0)
	_check(shootout.getCombatStat(tank, "style") == enemyStyle, "production direct enemy Style derives from Taffyin'")

	var allyMxBase = allyB.mxHp
	var allyHpBase = allyB.hp
	shootout.effectManager.applyEffect(allyB.name, {
		"op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 4, "turns": 2,
	}, "Phase3Buffer")
	_check(allyB.mxHp == allyMxBase + 4, "production MxHP commit reconciles max HP")
	_check(allyB.hp == allyHpBase, "a damaged actor preserves missing HP when max increases mid-fight")
	shootout.effectManager.cleanse(allyB.name, "stat_modifier", 9)
	_check(allyB.mxHp == allyMxBase and allyB.hp == allyHpBase, "production MxHP expiry/cleanse reverts without changing immutable base")

	# U2: while the Move picker is open, clicking a field actor commits the move
	# to that actor's column instead of requiring the Forward/Backward icon.
	var actingName = shootout.turnManager.currentActorName()
	var actingActor = shootout.getActor(actingName)
	var destinationActor = null
	for enemyName in enemies:
		var candidate = shootout.getActor(str(enemyName))
		if candidate != null and shootout.turnManager.getActorPosition(candidate.name) != shootout.turnManager.getActorPosition(actingName):
			destinationActor = candidate
			break
	if actingActor != null and destinationActor != null:
		var destination = shootout.turnManager.getActorPosition(destinationActor.name)
		shootout.playerHasControl = true
		shootout.playerAction = true
		shootout.ui._on_move_act_clicked()
		_check(shootout.ui.isRepositionPickerOpen(), "the Move picker is open before the field click")
		shootout.selectActor(destinationActor.name)
		_check(shootout.turnManager.getActorPosition(actingName) == destination, "clicking a field actor repositions to its column")
		_check(!shootout.ui.isRepositionPickerOpen(), "the field reposition closes the Move picker")

	globals.itemsData = originalItems
	globals.movesData = originalMoves
	shootout.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		printerr("%d CHECK(S) FAILED" % failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
