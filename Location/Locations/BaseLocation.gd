extends Node2D

## Premade/quest Location shell (Docs/System Design/Journal/Quests.md and the
## Bank Robbery trigger contract). Owns the fade, cutscene triggers, exits and
## the player spawn for the arc Location family.

## Cutscene arc this Location's triggers belong to. Empty keeps the current global
## arc, which is what the prologue relies on.
@export var cutsceneArc := ""

var playCutsceneNext = false
## Set when the authored exit leaves the Location row for the Overworld;
## the fade completion then loads the Overworld scene.
var overworldExitNext = false
## Set when an exit targets an explicit scene key (for example a Town or a WFC
## Location); the fade completion loads that key instead of the arc Location.
var sceneKeyExitNext := ""
var sceneKeyExitContext := {}

func initLocation() -> void:
	if get_node_or_null("Cutscenes"):
		for cutsceneNode in $Cutscenes.get_children():
			if Cutscene.playedCutscenes.get(str(cutsceneNode.name), false):
				for cutsceneArea in cutsceneNode.get_children():
					cutsceneArea.monitoring = false
	var player = load("res://Actors/Location/PlayerLocationActor.tscn").instantiate()
	player.position = Locations.currentLocation.playerPosition
	add_child(player)
	$Fade.play("Fade In")

func playCutscene(_body: Node2D, cutsceneName: StringName):
	var name := str(cutsceneName)
	# The arc selects the data file, the setting path and the played/gate lookup.
	if !cutsceneArc.is_empty():
		Cutscene.cutsceneArc = cutsceneArc
	# A cutscene whose quest completion is not applicable yet stays inert; the
	# trigger must not consume a story beat before its gameplay prerequisite. The
	# blocking objective belongs in the Journal, never in a world-space label.
	if !Cutscene.canPlayCutscene(name):
		return
	Cutscene.cutsceneName = name
	playCutsceneNext = true
	$Fade.play("Fade Out")


## An exit target is an Overworld exit when it carries `overworld: true` plus a
## `chunk`/`tile` pair; every other exit swaps to a premade Location.
func isOverworldExit(exitTo: Dictionary) -> bool:
	return bool(exitTo.get("overworld", false))


## Seeds the shared Overworld entry anchor from an authored exit target.
## Returns false (and changes nothing) on malformed chunk/tile data.
func applyOverworldExit(exitTo: Dictionary) -> bool:
	var chunkValue = exitTo.get("chunk", null)
	var tileValue = exitTo.get("tile", null)
	if typeof(chunkValue) != TYPE_VECTOR2I or typeof(tileValue) != TYPE_VECTOR2I:
		return false
	Overworld.setSpawn(chunkValue, tileValue)
	return true

func exitLocation(_body: Node2D, exitTo: Dictionary) -> void:
	if isOverworldExit(exitTo):
		if !applyOverworldExit(exitTo):
			push_warning("BaseLocation: malformed Overworld exit target %s." % [exitTo])
			return
		# The tutorial's scene-selection selector stops applying once the party
		# leaves its Location chain for the Overworld.
		Locations.currentQuest = ""
		Locations.enterOverworld()
		overworldExitNext = true
		$Fade.play("Fade Out")
		return
	# Explicit scene keys let an interior return to a Town or a WFC Location
	# instead of resolving through the arc Location path.
	var explicitKey := str(exitTo.get("sceneKey", ""))
	if !explicitKey.is_empty() and explicitKey != "location":
		var locationId := str(exitTo.get("location", "")).strip_edges()
		var playerPosition = exitTo.get("playerPosition", Vector2i.ZERO)
		if locationId.is_empty():
			push_warning("BaseLocation: scene-key exit is missing its location id.")
			return
		if bool(exitTo.get("isTown", false)):
			Locations.enterTown(locationId)
		else:
			Locations.enterNonTownLocation(locationId)
		Locations.currentLocation = { "location": locationId, "playerPosition": playerPosition }
		sceneKeyExitNext = explicitKey
		sceneKeyExitContext = { "location": locationId, "playerPosition": playerPosition }
		$Fade.play("Fade Out")
		return
	Locations.currentLocation = exitTo
	$Fade.play("Fade Out")


func _on_fade_animation_finished(animationName: StringName) -> void:
	if animationName == "Fade Out":
		if playCutsceneNext:
			HelperFunctions.changeSceneWhenReady("cutscene")
			return
		if overworldExitNext:
			overworldExitNext = false
			HelperFunctions.changeScene("overworld")
			return
		if !sceneKeyExitNext.is_empty():
			var sceneKey := sceneKeyExitNext
			var context := sceneKeyExitContext
			sceneKeyExitNext = ""
			sceneKeyExitContext = {}
			HelperFunctions.changeScene(sceneKey, context)
			return
		HelperFunctions.changeScene("location")
