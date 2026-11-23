extends Node2D


var playCutsceneNext = false
## Set when the authored exit leaves the Location row for the Overworld
## (commit 23); the fade completion then loads the Overworld scene.
var overworldExitNext = false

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
	# A cutscene whose quest completion is not applicable yet stays inert; the
	# trigger must not consume a story beat before its gameplay prerequisite.
	if !Cutscene.canPlayCutscene(name):
		_showPrerequisiteHint(_body, name)
		return
	Cutscene.cutsceneName = name
	playCutsceneNext = true
	$Fade.play("Fade Out")


func _showPrerequisiteHint(body: Node2D, cutsceneName: String) -> void:
	var director = get_node_or_null("Interaction/LocationInteractionDirector")
	if director == null or !director.has_method("showHint"):
		return
	var hintPosition := global_position
	if body is Node2D:
		hintPosition = body.global_position
	director.call("showHint", Cutscene.prerequisiteText(cutsceneName), hintPosition)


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
	Locations.currentLocation = exitTo
	$Fade.play("Fade Out")

func _on_fade_animation_finished(animationName: StringName) -> void:
	if animationName == "Fade Out":
		if playCutsceneNext:
			HelperFunctions.changeScene("cutscene")
			return
		if overworldExitNext:
			overworldExitNext = false
			HelperFunctions.changeScene("overworld")
			return
		HelperFunctions.changeScene("location")
