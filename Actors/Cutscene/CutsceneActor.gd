extends Node2D

const AnimationServiceScript = preload("res://Globals/ActorAnimationService.gd")
const ShadowScript = preload("res://Nodes/Actor Shadow/ActorShadow.gd")

var actorName


func initCutsceneActor(actorType, actorNameInit, actorPosition, actorFlip, actorIdleAnimation):
	# Cutscene performers resolve through the shared animation registry/service.
	# The service builds and wires the actor's animation nodes.
	var service = AnimationServiceScript.new()
	var animations = service.forActor(actorType, actorNameInit)
	if animations == null:
		push_warning("CutsceneActor: no animations for '{actorName}' ({actorType})".format({ "actorName": actorNameInit, "actorType": actorType }))
		return
	var idleAnimation = service.idleForActor(actorNameInit, actorIdleAnimation)
	animations.initAnimations(idleAnimation)
	name = actorNameInit
	animations.name = actorNameInit
	position = actorPosition
	if actorFlip:
		animations.flipAnimation()
	animations.playAnimation(idleAnimation)
	add_child(animations)
	# Drop shadow under the performer (see Nodes/Actor Shadow/ActorShadow.gd).
	ShadowScript.attachTo(animations)
