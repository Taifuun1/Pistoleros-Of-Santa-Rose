extends SceneTree

## Authoring pass for the Bank Robbery stages and Locations
## (Docs/System Design/Bank Robbery Implementation Plan.md, B3.3/B3.4).
## Builds the 12 cutscene setting scenes under Location/Locations/Bank Robbery/
## and the saloon, ranch, Snakeflats and bank Locations, with their triggers and
## doors. Placeholder blockout art on purpose: the art pass is B4.
##
##   godot --headless --path . --script res://Tools/AuthorBankRobberyLocations.gd

const ARC := "Bank Robbery"
const STAGE_ROOT := "res://Location/Locations/Bank Robbery/"
const BASE_LOCATION := "res://Location/Locations/BaseLocation.gd"
const PREGENERATED := "res://Location/Locations/PregeneratedLocation.gd"
const FADE := "res://Cutscenes/Generic Cutscenes/Fade.tscn"
const TRIGGER := "res://Nodes/Cutscene/Cutscene.tscn"
const PLAYER := "res://Actors/Location/PlayerLocationActor.tscn"
const DIRECTOR := "res://Nodes/Interaction/LocationInteractionDirector.tscn"
const DOOR := "res://Nodes/Interaction/SceneDoor.tscn"
const ENCOUNTER := "res://Location/Entities/Quest/QuestEncounterTrigger.tscn"
const HOUSE := "res://Location/House/House.tscn"
const SAFE := "res://Assets/Indoor Objects/Safe.png"
const SALOON_ART := "res://Assets/Buildings/SaloonYellow.png"
const HOUSE_ART := "res://Assets/Buildings/HouseYellow.png"

## Canonical cutscene names: the trigger name, the setting folder, the PascalCase
## scene file and the data file base all derive from this one string.
const STAGES := {
	"Arrival to Lazysprings": {},
	"Talk at Saloon": {},
	"Texas Freedom Ranch": {},
	"Texas Freedom Fight End": {},
	"Texas Freedom Escape": {},
	"Brewery After Money": {},
	"Arrival at Snakeflats": {},
	"In the Bank": {"safe": true},
	"Outside Bank": {},
	"After Fight": {},
	"W G Leaves With Gwyneth": {},
	"After Robbery Saloon": {},
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for displayName in STAGES:
		_build_stage(displayName, STAGES[displayName])
	_build_saloon()
	_build_ranch()
	_build_snakeflats()
	_build_bank()
	print("Bank Robbery stages and Locations authored.")
	quit()


func _pascal(text: String) -> String:
	return text.capitalize().replace(" ", "")


func _save(root: Node2D, path: String) -> void:
	var slash := path.rfind("/")
	var directory := path.substr(0, slash)
	if !DirAccess.dir_exists_absolute(directory):
		DirAccess.make_dir_recursive_absolute(directory)
	_adopt(root, root)
	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		push_error("AuthorBankRobberyLocations: could not pack " + path)
		root.free()
		return
	if ResourceSaver.save(packed, path) != OK:
		push_error("AuthorBankRobberyLocations: could not save " + path)
	root.free()
	print("Wrote ", path)


func _adopt(node: Node, root: Node) -> void:
	for child in node.get_children():
		child.owner = root
		_adopt(child, root)


func _build_stage(displayName: String, options: Dictionary) -> void:
	var root := Node2D.new()
	root.name = _pascal(displayName)
	root.set_script(load(BASE_LOCATION))
	root.set("cutsceneArc", ARC)
	_add_ground(root, Vector2(320, 220))
	_add_fade(root)
	if bool(options.get("safe", false)):
		_add_sprite(root, "Bank Safe", SAFE, Vector2(560, 200))
		_add_particles(root, "SafeExplosion", Vector2(560, 210))
	_save(root, "%s%s/%s.tscn" % [STAGE_ROOT, displayName, _pascal(displayName)])


func _build_saloon() -> void:
	var root := _new_location("LazyspringsSaloon", PREGENERATED)
	_add_ground(root, Vector2(320, 240))
	_add_sprite(root, "Saloon Interior", SALOON_ART, Vector2(320, 140))
	_add_player(root, Vector2(320, 330))
	_add_director(root)
	_add_scene_door(root, "Street Door", Vector2(320, 370), {
		"targetLocation": "Lazysprings", "targetPosition": Vector2i(320, 320), "targetIsTown": true,
	})
	_add_cutscene_trigger(root, "Talk at Saloon", Vector2(320, 330))
	_add_cutscene_trigger(root, "After Robbery Saloon", Vector2(320, 330), {
		"requiresObjectiveCompleted": "bank_robbery:escape_snakeflats",
	})
	_save(root, "res://Location/Locations/Lazysprings Saloon/Lazysprings Saloon.tscn")


func _build_ranch() -> void:
	var root := _new_location("TexasFreedomRanch", PREGENERATED)
	_add_ground(root, Vector2(320, 240))
	_add_house(root, "Ranch House", HOUSE_ART, Vector2(520, 120))
	_add_house(root, "Barn", SALOON_ART, Vector2(140, 120))
	_add_player(root, Vector2(320, 330))
	_add_director(root)
	_add_cutscene_trigger(root, "Texas Freedom Ranch", Vector2(320, 330))
	_add_encounter(root, "Ranch Showdown", Vector2(520, 300), "get_horses_from_texas_freedom", "res://Data/Shootout/Encounters/TexasFreedomStandoff.gd")
	_add_cutscene_trigger(root, "Texas Freedom Fight End", Vector2(520, 300), {
		"requiresObjectiveCompleted": "bank_robbery:get_horses_from_texas_freedom",
	})
	_add_scene_door(root, "Trail Out", Vector2(320, 380), {"useOverworld": true})
	_save(root, "res://Location/Locations/Texas Freedom Ranch/Texas Freedom Ranch.tscn")


func _build_snakeflats() -> void:
	var root := _new_location("Snakeflats", PREGENERATED)
	_add_ground(root, Vector2(320, 240))
	_add_house(root, "Bank", HOUSE_ART, Vector2(520, 140))
	_add_house(root, "Houses", HOUSE_ART, Vector2(160, 140))
	_add_player(root, Vector2(320, 330))
	_add_director(root)
	_add_cutscene_trigger(root, "Arrival at Snakeflats", Vector2(320, 330))
	_add_scene_door(root, "Bank Door", Vector2(520, 220), {
		"targetLocation": "Snakeflats Bank", "targetPosition": Vector2i(320, 330),
	})
	_add_encounter(root, "Sheriff Ambush", Vector2(480, 300), "escape_snakeflats", "res://Data/Shootout/Encounters/SnakeflatsSheriffAmbush.gd")
	_add_cutscene_trigger(root, "After Fight", Vector2(480, 300), {
		"requiresObjectiveCompleted": "bank_robbery:escape_snakeflats",
	})
	_add_scene_door(root, "Trail Out", Vector2(320, 380), {"useOverworld": true})
	_save(root, "res://Location/Locations/Snakeflats/Snakeflats.tscn")


func _build_bank() -> void:
	var root := _new_location("SnakeflatsBank", PREGENERATED)
	_add_ground(root, Vector2(320, 240))
	_add_sprite(root, "Bank Safe", SAFE, Vector2(560, 200))
	_add_player(root, Vector2(320, 330))
	_add_director(root)
	_add_scene_door(root, "Street Door", Vector2(320, 370), {
		"targetLocation": "Snakeflats", "targetPosition": Vector2i(520, 250),
	})
	_add_cutscene_trigger(root, "In the Bank", Vector2(320, 330))
	_save(root, "res://Location/Locations/Snakeflats Bank/Snakeflats Bank.tscn")



func _new_location(scriptName: String, scriptPath: String) -> Node2D:
	var root := Node2D.new()
	root.name = scriptName
	root.set_script(load(scriptPath))
	return root


func _add_ground(root: Node2D, center: Vector2) -> void:
	var half := Vector2(420, 220)
	var polygon := Polygon2D.new()
	polygon.name = "Ground"
	polygon.polygon = PackedVector2Array([
		center + Vector2(-half.x, -half.y),
		center + Vector2(half.x, -half.y),
		center + Vector2(half.x, half.y),
		center + Vector2(-half.x, half.y),
	])
	polygon.color = Color(0.42, 0.33, 0.24, 1.0)
	polygon.z_index = -10
	root.add_child(polygon)


func _add_sprite(root: Node2D, nodeName: String, texturePath: String, position: Vector2) -> void:
	var sprite := Sprite2D.new()
	sprite.name = nodeName
	sprite.texture = load(texturePath)
	sprite.position = position
	root.add_child(sprite)


func _add_house(root: Node2D, nodeName: String, texturePath: String, position: Vector2) -> void:
	var house = load(HOUSE).instantiate()
	house.name = nodeName
	house.position = position
	house.set("texture", load(texturePath))
	root.add_child(house)


func _add_fade(root: Node2D) -> void:
	var fade = load(FADE).instantiate()
	fade.name = "Fade"
	root.add_child(fade)


func _add_player(root: Node2D, position: Vector2) -> void:
	var player = load(PLAYER).instantiate()
	player.name = "PlayerActor"
	player.position = position
	root.add_child(player)


func _add_director(root: Node2D) -> void:
	var director = load(DIRECTOR).instantiate()
	director.name = "InteractionDirector"
	root.add_child(director)


func _add_cutscene_trigger(root: Node2D, displayName: String, position: Vector2, gate := {}) -> void:
	var trigger = load(TRIGGER).instantiate()
	trigger.name = "Cutscene " + _pascal(displayName)
	trigger.position = position
	trigger.set("cutsceneName", displayName)
	trigger.set("cutsceneArc", ARC)
	trigger.set("requiresObjectiveCompleted", str(gate.get("requiresObjectiveCompleted", "")))
	var shape := CollisionShape2D.new()
	shape.name = "TriggerShape"
	var circle := CircleShape2D.new()
	circle.radius = 16.0
	shape.shape = circle
	trigger.add_child(shape)
	root.add_child(trigger)


func _add_scene_door(root: Node2D, nodeName: String, position: Vector2, config: Dictionary) -> void:
	var door = load(DOOR).instantiate()
	door.name = nodeName
	door.position = position
	door.set("targetLocation", str(config.get("targetLocation", "")))
	door.set("targetPosition", config.get("targetPosition", Vector2i.ZERO))
	door.set("targetIsTown", bool(config.get("targetIsTown", false)))
	door.set("useOverworld", bool(config.get("useOverworld", false)))
	root.add_child(door)


func _add_encounter(root: Node2D, nodeName: String, position: Vector2, objectiveId: String, encounterPath: String) -> void:
	var trigger = load(ENCOUNTER).instantiate()
	trigger.name = nodeName
	trigger.position = position
	trigger.set("questId", "bank_robbery")
	trigger.set("objectiveId", objectiveId)
	trigger.set("encounterPath", encounterPath)
	trigger.set("zoneId", "wild_west")
	root.add_child(trigger)


func _add_particles(root: Node2D, nodeName: String, position: Vector2) -> void:
	var particles := CPUParticles2D.new()
	particles.name = nodeName
	particles.position = position
	particles.emitting = false
	particles.one_shot = true
	particles.amount = 24
	particles.lifetime = 0.6
	particles.explosiveness = 1.0
	particles.direction = Vector2.UP
	particles.spread = 180.0
	particles.gravity = Vector2(0, 200)
	particles.color = Color(1.0, 0.72, 0.25, 1.0)
	root.add_child(particles)
