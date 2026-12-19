extends Node2D

## Shared initializer for pregenerated Locations (Docs/System Design/Iterative/Location
## Vendors Implementation.md). SceneManager passes an explicit
## playerPosition when returning from a vendor room; ordinary entries leave the
## authored static player position untouched.

func initScene(context: Dictionary) -> void:
	if !context.has("playerPosition"):
		return
	var player = get_node_or_null("Entities/Actors/PlayerActor")
	if player == null:
		player = get_node_or_null("PlayerActor")
	if player is Node2D:
		player.global_position = context["playerPosition"]


## Cutscene entry for pregenerated interiors: the authored gate runs in the
## trigger (arc + requirements), so this only refuses a non-playable or already
## played beat and routes into the shared cutscene scene.
func playCutscene(_body: Node2D, cutsceneName: StringName) -> void:
	var name := str(cutsceneName)
	if !Cutscene.canPlayCutscene(name):
		return
	Cutscene.cutsceneName = name
	HelperFunctions.changeSceneWhenReady("cutscene")
