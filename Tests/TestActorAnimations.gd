extends SceneTree

## Headless validation for the shared actor animation service (Docs/System
## Design/Actor Animations.md): registry-built SpriteFrames, the
## generated playback library, weapon-idle selection, unknown-actor/state
## degradation and the legacy-scene merge. Run with: godot --headless --script
## res://Tests/TestActorAnimations.gd

const AnimationServiceScript = preload("res://Globals/ActorAnimationService.gd")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var service = AnimationServiceScript.new()

	print("--- Registry-built frames ---")
	var walker = service.forActor("Named People", "Walker Langley")
	_check(walker != null, "Walker Langley resolves through the registry")
	if walker != null:
		var frames: SpriteFrames = walker.get_node("AnimationSprite").sprite_frames
		# Walker's full state set comes from the registry data.
		# No per-actor Walker animation scene is required.
		for state in ["Idle", "Idle Look", "Idle Revolver", "Idle Rifle", "Run", "Walk", "Ponder", "Push Hat", "Tip", "Throw", "Shoot Revolver", "Shoot Rifle", "Snap", "Draw Revolver Cool", "Draw Revolver Super Cool"]:
			_check(frames.has_animation(state), "the registry builds '%s'" % state)
		_check(frames.get_frame_count("Idle") == 8 and !frames.get_animation_loop("Idle"), "Idle keeps its frame count and non-looping flag")
		_check(frames.get_frame_count("Ponder") == 18 and frames.get_frame_count("Draw Revolver Super Cool") == 30, "the converted extra states keep their frame counts")
		_check(frames.get_frame_count("Shoot Rifle") == 9, "Shoot Rifle follows the shrunken 360px sheet (9 frames)")
		var idleFrame: Texture2D = frames.get_frame_texture("Idle", 0)
		_check(idleFrame is AtlasTexture and is_equal_approx((idleFrame as AtlasTexture).region.size.x, 40.0), "registry frames slice 40px cells from the sheet")
		var player: AnimationPlayer = walker.get_node("AnimationPlayer")
		_check(player.has_animation("Idle"), "the generated playback library drives the states")
		var idleAnimation: Animation = player.get_animation("Idle")
		_check(int(idleAnimation.track_get_key_value(0, 0)) == 0, "the playback track keys frame indices")
		# Uniform states play at
		# their authored step, non-uniform states keep the hand-held key times.
		_check(is_equal_approx(player.get_animation("Ponder").length, 18 * 0.2), "SpriteFrames-only states keep the legacy 5fps step")
		var shootRevolver: Animation = player.get_animation("Shoot Revolver")
		_check(is_equal_approx(shootRevolver.track_get_key_time(0, 1), 0.5) and is_equal_approx(shootRevolver.track_get_key_time(0, 8), 1.35), "Shoot Revolver keeps the legacy draw and recoil holds")
		_check(is_equal_approx(shootRevolver.length, 1.65), "Shoot Revolver keeps the legacy total length")
		var shootRifle: Animation = player.get_animation("Shoot Rifle")
		_check(shootRifle.track_get_key_count(0) == 10 and int(shootRifle.track_get_key_value(0, 9)) == 0, "Shoot Rifle plays the legacy ten-entry sequence ending on the return-to-ready frame 0")
		_check(is_equal_approx(shootRifle.track_get_key_time(0, 6), 0.3) and is_equal_approx(shootRifle.track_get_key_time(0, 7), 0.65) and is_equal_approx(shootRifle.track_get_key_time(0, 9), 0.75) and is_equal_approx(shootRifle.length, 1.0), "Shoot Rifle keeps the fired-frame hold, the return-to-ready hold and the legacy 1.0s length")
		_check(is_equal_approx(player.get_animation("Snap").length, 1.6), "Snap keeps the legacy total length")
	_check(walker.get_node("AnimationSprite").offset == Vector2(0, -15), "the authored sprite offset is preserved")

	print("\n--- Cached frames are shared between instances ---")
	var walker2 = service.forActor("Named People", "Walker Langley")
	_check(walker2 != null and walker2.get_node("AnimationSprite").sprite_frames == walker.get_node("AnimationSprite").sprite_frames, "two instances share one SpriteFrames resource")
	if walker2 != null:
		walker2.free()

	print("\n--- Weapon idle selection ---")
	_check(service.idleForWeapon("WalkerLangley", "revolver") == "Idle Revolver", "the revolver idle comes from idleByWeapon")
	_check(service.idleForWeapon("WalkerLangley0", "rifle") == "Idle Rifle", "indexed Shootout actor ids resolve weapon idles")
	_check(service.idleForWeapon("WalkerLangley", "rifle") == "Idle Rifle", "the rifle idle comes from idleByWeapon")
	_check(service.idleForWeapon("WalkerLangley", "shotgun") == "Idle Rifle", "shotguns use the rifle idle")
	_check(service.idleForWeapon("WalkerLangley", "lasso") == "Idle", "lassos use the base idle")
	_check(service.idleForWeapon("WalkerLangley", "melee") == "Idle", "weapons without an authored idle fall back to the default")
	_check(service.idleForWeapon("KipleyPistolero", "melee") == "Idle Revolver", "weapons without an authored idle use the actor's default idle")
	_check(service.idleForWeapon("UnknownActor", "revolver") == "Idle", "unregistered actors fall back to the default idle")

	print("\n--- Commit 17 registry actors ---")
	var pistolero = service.forActor("Bandits", "Kipley Pistolero0")
	_check(pistolero != null, "the indexed Kipley Pistolero spawn id resolves through the registry")
	if pistolero != null:
		var pistoleroFrames: SpriteFrames = pistolero.get_node("AnimationSprite").sprite_frames
		_check(pistoleroFrames.has_animation("Idle Revolver") and pistoleroFrames.get_frame_count("Idle Revolver") == 8, "the Kipley Pistolero builds its authored revolver states")
		_check(pistoleroFrames.has_animation("Shoot Revolver") and pistoleroFrames.get_frame_count("Shoot Revolver") == 11, "the Kipley Pistolero Draw Revolver sheet slices 11 frames")
	pistolero.free()
	var aiyana = service.forActor("Named People", "Aiyana")
	_check(aiyana != null, "Aiyana resolves through the registry")
	if aiyana != null:
		var aiyanaFrames: SpriteFrames = aiyana.get_node("AnimationSprite").sprite_frames
		for state in ["Idle", "Idle Revolver", "Idle Rifle", "Run", "Walk", "Shoot Revolver", "Shoot Rifle", "Throw"]:
			_check(aiyanaFrames.has_animation(state), "Aiyana builds '%s'" % state)
		# The draw timings are shared authored data for every
		# actor whose draw sheets slice the same frame counts.
		var aiyanaRevolver: Animation = aiyana.get_node("AnimationPlayer").get_animation("Shoot Revolver")
		_check(is_equal_approx(aiyanaRevolver.track_get_key_time(0, 1), 0.5) and is_equal_approx(aiyanaRevolver.length, 1.65), "Aiyana's Shoot Revolver carries the shared legacy timing")
		_check(is_equal_approx(aiyana.get_node("AnimationPlayer").get_animation("Shoot Rifle").track_get_key_time(0, 6), 0.3), "Aiyana's Shoot Rifle carries the shared legacy timing")
		aiyana.free()
	var guard = service.forActor("Bandits", "Kipley Bobtail Guard")
	_check(guard != null, "the Kipley Bobtail Guard resolves through the registry")
	if guard != null:
		var guardRifle: Animation = guard.get_node("AnimationPlayer").get_animation("Shoot Rifle")
		_check(guardRifle.track_get_key_count(0) == 10 and is_equal_approx(guardRifle.track_get_key_time(0, 9), 0.75), "the rifle bandit's Shoot Rifle carries the shared legacy sequence")
		guard.free()
	_check(service.idleForWeapon("KipleyBobtailGuard", "rifle") == "Idle Rifle", "the Kipley rifle bandit's idle comes from idleByWeapon")
	_check(service.idleForWeapon("KipleyBobtailGuard", "revolver") == "Idle Rifle", "the Kipley rifle bandit's default idle matches its carried weapon")
	var cardenas = service.forActor("Named People", "Manuel Cárdenas")
	_check(cardenas != null, "Manuel Cárdenas resolves through the registry (accented id)")
	if cardenas != null:
		cardenas.free()

	print("\n--- Unknown actors and the runtime contract ---")
	var inlinePistolero = service.forActor("Bandits", "Kipley Pistolero0")
	_check(inlinePistolero != null, "indexed spawn ids resolve to the un-indexed registry entry")
	if inlinePistolero != null:
		inlinePistolero.free()
	_check(service.forActor("Named People", "Nobody") == null, "an unregistered actor without a legacy scene resolves to null")
	_check(walker.has_method("playAnimation") and walker.has_method("initAnimations"), "the built node runs the shared Animations.gd runtime")
	root.add_child(walker)
	walker.initAnimations("Idle", -1)
	walker.playAnimation("Idle")
	_check(walker.get_node("AnimationSprite").animation == &"Idle", "playAnimation drives the generated playback")
	# Attack acts must not loop: Animations.gd's finished->replay handler owns
	# looping, and the sequencer closes each act on animation_finished.
	_check(walker.get_node("AnimationPlayer").get_animation("Shoot Revolver").loop_mode == Animation.LOOP_NONE, "act animations stay LOOP_NONE like the legacy library")
	var finishedAct := [false]
	walker.get_node("AnimationPlayer").animation_finished.connect(func(_n): finishedAct[0] = true)
	walker.playAnimation("Shoot Revolver", true, true)
	await create_timer(2.0).timeout
	_check(finishedAct[0], "a one-shot act reaches animation_finished")
	_check(walker.get_node("AnimationSprite").animation == &"Idle", "a finished one-shot act returns to idle")
	walker.free()

	print("\n--- Legacy fallback keeps unregistered actors working ---")
	var legacy = service.forActor("Named People", "Some Gunslinger")
	_check(legacy == null, "an actor with neither registry nor legacy scene resolves to null")
	# The Overworld rabbit resolves through the
	# registry runtime.
	var overworldRabbit = service.forActor("Animals", "FluffyRabbit", { "overworld": true })
	_check(overworldRabbit != null, "the Overworld rabbit resolves through the overworld registry runtime")
	if overworldRabbit != null:
		var idleSprite = overworldRabbit.get_node_or_null("Idle")
		_check(idleSprite != null and idleSprite is Sprite2D, "the overworld runtime builds a per-state Sprite2D")
		if idleSprite != null:
			var canvas = idleSprite.texture
			_check(canvas is CanvasTexture and canvas.normal_texture != null, "the overworld state keeps its CanvasTexture normal map")
			_check(idleSprite.hframes == 4, "the overworld state keeps its hframes")
		var rabbitPlayer: AnimationPlayer = overworldRabbit.get_node("AnimationPlayer")
		_check(rabbitPlayer.has_animation("Idle") and rabbitPlayer.get_animation("Idle").loop_mode == Animation.LOOP_LINEAR, "overworld states loop like the legacy scenes")
		_check(rabbitPlayer.autoplay == "Idle", "the overworld runtime autoplays its idle")
		var unregisteredOverworld = service.forActor("Animals", "Some Rabbit", { "overworld": true })
		_check(unregisteredOverworld == null, "an unregistered Overworld actor with no legacy scene resolves to null")
		overworldRabbit.free()

	print("\n--- Commit 20 registry actors ---")
	var cassidy = service.forActor("Bandits", "Cassidy Pistolero0")
	_check(cassidy != null, "the indexed Cassidy Pistolero spawn id resolves through the registry")
	if cassidy != null:
		var cassidyFrames: SpriteFrames = cassidy.get_node("AnimationSprite").sprite_frames
		_check(cassidyFrames.has_animation("Idle Revolver") and cassidyFrames.get_frame_count("Idle Revolver") == 8, "the Cassidy Pistolero builds its revolver idle")
		_check(cassidyFrames.has_animation("Shoot Revolver") and cassidyFrames.get_frame_count("Shoot Revolver") == 11, "the Cassidy Hills Draw Revolver sheet slices 11 frames")
		_check(is_equal_approx(cassidy.get_node("AnimationPlayer").get_animation("Shoot Revolver").length, 1.65), "the Cassidy draw carries the shared legacy timing")
		cassidy.free()
	var cassidyGuard = service.forActor("Bandits", "Cassidy Guard")
	_check(cassidyGuard != null, "the Cassidy Guard resolves through the registry")
	if cassidyGuard != null:
		var cassidyGuardFrames: SpriteFrames = cassidyGuard.get_node("AnimationSprite").sprite_frames
		_check(cassidyGuardFrames.has_animation("Idle Rifle") and cassidyGuardFrames.get_frame_count("Idle Rifle") == 8, "the Cassidy Guard builds its rifle idle")
		var cassidyRifle: Animation = cassidyGuard.get_node("AnimationPlayer").get_animation("Shoot Rifle")
		_check(cassidyRifle.track_get_key_count(0) == 10 and is_equal_approx(cassidyRifle.length, 1.0), "the hills rifle fighter plays the shared ten-entry sequence")
		cassidyGuard.free()
	for rifleName in ["Cassidy Whisperer", "Cassidy Rider", "Cassidy Bulldozer"]:
		var rifleActor = service.forActor("Bandits", rifleName)
		_check(rifleActor != null, "the %s resolves through the registry" % rifleName)
		if rifleActor != null:
			var rifleFrames: SpriteFrames = rifleActor.get_node("AnimationSprite").sprite_frames
			_check(rifleFrames.has_animation("Idle Rifle") and rifleFrames.has_animation("Shoot Rifle"), "the %s builds both authored rifle states" % rifleName)
			rifleActor.free()
	_check(service.idleForWeapon("CassidyGuard", "rifle") == "Idle Rifle", "the Cassidy Guard's idle comes from idleByWeapon")
	_check(service.idleForWeapon("CassidyPistolero", "revolver") == "Idle Revolver", "the Cassidy Pistolero's idle comes from idleByWeapon")

	print("\n--- Oakley Peak registry actors ---")
	var oakleyPistolero = service.forActor("Bandits", "Oakley Pistolero0")
	_check(oakleyPistolero != null, "the indexed Oakley Pistolero spawn id resolves through the registry")
	if oakleyPistolero != null:
		var oakleyPistoleroFrames: SpriteFrames = oakleyPistolero.get_node("AnimationSprite").sprite_frames
		_check(oakleyPistoleroFrames.has_animation("Idle Revolver") and oakleyPistoleroFrames.get_frame_count("Idle Revolver") == 8, "the Oakley Pistolero builds its revolver idle")
		_check(oakleyPistoleroFrames.has_animation("Shoot Revolver") and oakleyPistoleroFrames.get_frame_count("Shoot Revolver") == 11, "the Oakley Pistolero builds its shared revolver draw")
		_check(is_equal_approx(oakleyPistolero.get_node("AnimationPlayer").get_animation("Shoot Revolver").length, 1.65), "the Oakley Peak revolver draw keeps the shared legacy timing")
		oakleyPistolero.free()
	var oakleyGuard = service.forActor("Bandits", "Oakley Guard")
	_check(oakleyGuard != null, "the Oakley Guard resolves through the registry")
	if oakleyGuard != null:
		var oakleyGuardFrames: SpriteFrames = oakleyGuard.get_node("AnimationSprite").sprite_frames
		_check(oakleyGuardFrames.has_animation("Idle Rifle") and oakleyGuardFrames.get_frame_count("Idle Rifle") == 8, "the Oakley Guard builds its rifle idle")
		var oakleyRifle: Animation = oakleyGuard.get_node("AnimationPlayer").get_animation("Shoot Rifle")
		_check(oakleyRifle.track_get_key_count(0) == 10 and is_equal_approx(oakleyRifle.length, 1.0), "the Oakley Guard plays the shared ten-entry rifle sequence")
		oakleyGuard.free()
	for oakleyRifleName in ["Oakley Whisperer", "Oakley Rider", "Oakley Bulldozer"]:
		var oakleyRifleActor = service.forActor("Bandits", oakleyRifleName)
		_check(oakleyRifleActor != null, "the %s resolves through the registry" % oakleyRifleName)
		if oakleyRifleActor != null:
			var oakleyRifleFrames: SpriteFrames = oakleyRifleActor.get_node("AnimationSprite").sprite_frames
			_check(oakleyRifleFrames.has_animation("Idle Rifle") and oakleyRifleFrames.has_animation("Shoot Rifle"), "the %s builds both authored rifle states" % oakleyRifleName)
			oakleyRifleActor.free()
	_check(service.idleForWeapon("OakleyGuard", "rifle") == "Idle Rifle", "the Oakley Guard's idle comes from idleByWeapon")
	_check(service.idleForWeapon("OakleyPistolero", "revolver") == "Idle Revolver", "the Oakley Pistolero's idle comes from idleByWeapon")

	print("\n--- Urie Prairie registry actors ---")
	var uriePistolero = service.forActor("Bandits", "Urie Pistolero0")
	_check(uriePistolero != null, "the indexed Urie Pistolero spawn id resolves through the registry")
	if uriePistolero != null:
		var uriePistoleroFrames: SpriteFrames = uriePistolero.get_node("AnimationSprite").sprite_frames
		_check(uriePistoleroFrames.has_animation("Idle Revolver") and uriePistoleroFrames.get_frame_count("Idle Revolver") == 8, "the Urie Pistolero builds its revolver idle")
		_check(uriePistoleroFrames.has_animation("Shoot Revolver") and uriePistoleroFrames.get_frame_count("Shoot Revolver") == 11, "the Urie Pistolero builds its shared revolver draw")
		_check(is_equal_approx(uriePistolero.get_node("AnimationPlayer").get_animation("Shoot Revolver").length, 1.65), "the Urie Prairie revolver draw keeps the shared legacy timing")
		uriePistolero.free()
	var urieGuard = service.forActor("Bandits", "Urie Guard")
	_check(urieGuard != null, "the Urie Guard resolves through the registry")
	if urieGuard != null:
		var urieGuardFrames: SpriteFrames = urieGuard.get_node("AnimationSprite").sprite_frames
		_check(urieGuardFrames.has_animation("Idle Rifle") and urieGuardFrames.get_frame_count("Idle Rifle") == 8, "the Urie Guard builds its rifle idle")
		var urieRifle: Animation = urieGuard.get_node("AnimationPlayer").get_animation("Shoot Rifle")
		_check(urieRifle.track_get_key_count(0) == 10 and is_equal_approx(urieRifle.length, 1.0), "the Urie Guard plays the shared ten-entry rifle sequence")
		urieGuard.free()
	for urieRifleName in ["Urie Whisperer", "Urie Rider", "Urie Bulldozer"]:
		var urieRifleActor = service.forActor("Bandits", urieRifleName)
		_check(urieRifleActor != null, "the %s resolves through the registry" % urieRifleName)
		if urieRifleActor != null:
			var urieRifleFrames: SpriteFrames = urieRifleActor.get_node("AnimationSprite").sprite_frames
			_check(urieRifleFrames.has_animation("Idle Rifle") and urieRifleFrames.has_animation("Shoot Rifle"), "the %s builds both authored rifle states" % urieRifleName)
			urieRifleActor.free()
	_check(service.idleForWeapon("UrieGuard", "rifle") == "Idle Rifle", "the Urie Guard's idle comes from idleByWeapon")
	_check(service.idleForWeapon("UriePistolero", "revolver") == "Idle Revolver", "the Urie Pistolero's idle comes from idleByWeapon")

	print("\n--- Tillhill Marsh registry actors ---")
	var tillhillPistolero = service.forActor("Bandits", "Tillhill Pistolero0")
	_check(tillhillPistolero != null, "the indexed Tillhill Pistolero spawn id resolves through the registry")
	if tillhillPistolero != null:
		var tillhillPistoleroFrames: SpriteFrames = tillhillPistolero.get_node("AnimationSprite").sprite_frames
		_check(tillhillPistoleroFrames.has_animation("Idle Revolver") and tillhillPistoleroFrames.get_frame_count("Idle Revolver") == 8, "the Tillhill Pistolero builds its revolver idle")
		_check(tillhillPistoleroFrames.has_animation("Shoot Revolver") and tillhillPistoleroFrames.get_frame_count("Shoot Revolver") == 11, "the Tillhill Pistolero builds its shared revolver draw")
		_check(is_equal_approx(tillhillPistolero.get_node("AnimationPlayer").get_animation("Shoot Revolver").length, 1.65), "the Tillhill Marsh revolver draw keeps the shared legacy timing")
		tillhillPistolero.free()
	var tillhillGuard = service.forActor("Bandits", "Tillhill Guard")
	_check(tillhillGuard != null, "the Tillhill Guard resolves through the registry")
	if tillhillGuard != null:
		var tillhillGuardFrames: SpriteFrames = tillhillGuard.get_node("AnimationSprite").sprite_frames
		_check(tillhillGuardFrames.has_animation("Idle Rifle") and tillhillGuardFrames.get_frame_count("Idle Rifle") == 8, "the Tillhill Guard builds its rifle idle")
		var tillhillRifle: Animation = tillhillGuard.get_node("AnimationPlayer").get_animation("Shoot Rifle")
		_check(tillhillRifle.track_get_key_count(0) == 10 and is_equal_approx(tillhillRifle.length, 1.0), "the Tillhill Guard plays the shared ten-entry rifle sequence")
		tillhillGuard.free()
	for tillhillRifleName in ["Tillhill Whisperer", "Tillhill Rider", "Tillhill Bulldozer"]:
		var tillhillRifleActor = service.forActor("Bandits", tillhillRifleName)
		_check(tillhillRifleActor != null, "the %s resolves through the registry" % tillhillRifleName)
		if tillhillRifleActor != null:
			var tillhillRifleFrames: SpriteFrames = tillhillRifleActor.get_node("AnimationSprite").sprite_frames
			_check(tillhillRifleFrames.has_animation("Idle Rifle") and tillhillRifleFrames.has_animation("Shoot Rifle"), "the %s builds both authored rifle states" % tillhillRifleName)
			tillhillRifleActor.free()
	_check(service.idleForWeapon("TillhillGuard", "rifle") == "Idle Rifle", "the Tillhill Guard's idle comes from idleByWeapon")
	_check(service.idleForWeapon("TillhillPistolero", "revolver") == "Idle Revolver", "the Tillhill Pistolero's idle comes from idleByWeapon")

	print("\n--- Commit 21 boss and deputy registry actors ---")
	var wyatt = service.forActor("Named People", "Wyatt Garrett0")
	_check(wyatt != null, "the indexed Wyatt Garrett spawn id resolves through the registry")
	if wyatt != null:
		var wyattFrames: SpriteFrames = wyatt.get_node("AnimationSprite").sprite_frames
		for state in ["Idle", "Idle Revolver", "Idle Rifle", "Run", "Walk", "Shoot Revolver", "Shoot Rifle", "Throw", "Tip"]:
			_check(wyattFrames.has_animation(state), "Wyatt Garrett builds '%s'" % state)
		_check(wyattFrames.get_frame_count("Tip") == 14 and wyattFrames.get_frame_count("Shoot Revolver") == 11, "the boss sheets slice their authored frame counts")
		_check(is_equal_approx(wyatt.get_node("AnimationPlayer").get_animation("Shoot Revolver").length, 1.65), "the boss draw keeps the shared legacy timing")
		wyatt.free()
	var deputy = service.forActor("Named People", "Deputy")
	_check(deputy != null, "the Deputy resolves through the registry")
	if deputy != null:
		var deputyFrames: SpriteFrames = deputy.get_node("AnimationSprite").sprite_frames
		_check(deputyFrames.has_animation("Idle Rifle") and deputyFrames.has_animation("Shoot Rifle"), "the Deputy reuses the authored rifle guard states")
		deputy.free()
	_check(service.idleForWeapon("WyattGarrett", "revolver") == "Idle Revolver", "the boss revolver idle comes from idleByWeapon")
	_check(service.idleForWeapon("Deputy", "rifle") == "Idle Rifle", "the Deputy rifle idle comes from idleByWeapon")

	print("\n--- Commit 19: the player actors are registry data ---")
	var locationPlayer = service.forActor("Player", "Player Location")
	_check(locationPlayer != null, "the location player resolves through the registry")
	if locationPlayer != null:
		var locationFrames: SpriteFrames = locationPlayer.get_node("AnimationSprite").sprite_frames
		for state in ["Idle", "Run"]:
			_check(locationFrames.has_animation(state), "the location player builds '%s'" % state)
		_check(locationFrames.get_frame_count("Idle") == 8 and locationFrames.get_frame_count("Run") == 8, "the location states keep their frame counts")
		var idleSheet: Texture2D = locationFrames.get_frame_texture("Idle", 0)
		_check(idleSheet is AtlasTexture and (idleSheet as AtlasTexture).atlas.resource_path.ends_with("WalkerLangleyIdle.png"), "the location player idles with Walker Langley's authored sheet")
		if locationPlayer.get_node("AnimationPlayer").has_animation("Idle"):
			_check(is_equal_approx(locationPlayer.get_node("AnimationPlayer").get_animation("Idle").length, 0.8), "Idle keeps its authored 0.8s length")
		_check(locationPlayer.get_node("AnimationSprite").offset == Vector2(0, -15), "the location player keeps its sprite offset")
		locationPlayer.free()
	var wagon = service.forActor("Player", "Player Overworld")
	_check(wagon != null, "the overworld wagon resolves through the registry")
	if wagon != null:
		var wagonFrames: SpriteFrames = wagon.get_node("AnimationSprite").sprite_frames
		for state in ["Move Down", "Move Down Side", "Move Side", "Move Up", "Move Up Side"]:
			_check(wagonFrames.has_animation(state), "the wagon builds '%s'" % state)
		_check(wagonFrames.get_frame_count("Move Down") == 2 and wagonFrames.get_frame_count("Move Side") == 4, "the wagon states keep their frame counts")
		var sideFrame: Texture2D = wagonFrames.get_frame_texture("Move Side", 0)
		_check(sideFrame is AtlasTexture and is_equal_approx((sideFrame as AtlasTexture).region.size.x, 24.0), "the wagon slices 24px cells")
		_check(is_equal_approx(wagon.get_node("AnimationPlayer").get_animation("Move Side").length, 2.0), "the wagon keeps its slow authored steps")
		_check(wagon.get_node("AnimationSprite").offset == Vector2(0, -24), "the wagon keeps its sprite offset")
		wagon.free()

	print("\n--- Vendor NPCs resolve their authored idle ---")
	# The vendor path slices the authored sheet under `NPCs/Vendors`; a stale
	# sheet path leaves the actor with an empty SpriteFrames, so the vendor
	# draws nothing instead of failing loudly.
	var vendorSheets := {
		"GeneralStoreShopkeeper": "GeneralStoreShopkeeper.png",
		"GunstoreShopkeeper": "GunstoreShopkeeper.png",
		"OutfitterShopkeeper": "OutfitterShopkeeper.png",
		"BankShopkeeper": "BankShopkeeper.png",
		"NewspaperShopkeeper": "NewspaperShopkeeper.png",
	}
	for vendorActorId in vendorSheets:
		var shopkeeper = service.forActor("NPCs", vendorActorId)
		_check(shopkeeper != null, "%s resolves through the registry" % vendorActorId)
		if shopkeeper == null:
			continue
		var shopkeeperFrames: SpriteFrames = shopkeeper.get_node("AnimationSprite").sprite_frames
		_check(shopkeeperFrames.has_animation("Idle") and shopkeeperFrames.get_frame_count("Idle") == 8, "%s builds its authored 8-frame Idle" % vendorActorId)
		var shopkeeperFrame: Texture2D = shopkeeperFrames.get_frame_texture("Idle", 0)
		_check(shopkeeperFrame is AtlasTexture and (shopkeeperFrame as AtlasTexture).atlas.resource_path.ends_with("NPCs/Vendors/" + str(vendorSheets[vendorActorId])), "%s idle slices its Vendors sheet" % vendorActorId)
		var shopkeeperIdle: String = str(service.registry.defaultIdleFor(vendorActorId))
		_check(shopkeeper.get_node("AnimationPlayer").has_animation(shopkeeperIdle), "%s default idle '%s' is playable" % [vendorActorId, shopkeeperIdle])
		shopkeeper.free()

	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)
