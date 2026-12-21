extends Node2D

const AnimationServiceScript = preload("res://Globals/ActorAnimationService.gd")
const ShadowScript = preload("res://Nodes/Actor Shadow/ActorShadow.gd")


## Visual-only party member: no collision, prompts, events, Shootouts or
## gameplay registration (Docs/System Design/Overworld Spawns.md).
func initOverworldActor(actorName, actorType, localOffset) -> bool:
	var animations = AnimationServiceScript.new().forActor(actorType, actorName, { "overworld": true })
	if animations == null:
		push_warning("OverworldActor: no animations for '{actorName}' ({actorType})".format({ "actorName": actorName, "actorType": actorType }))
		return false
	name = actorName
	animations.name = actorName
	animations.playAnimation("Idle")
	add_child(animations)
	ShadowScript.attachTo(animations)
	position = localOffset
	return true