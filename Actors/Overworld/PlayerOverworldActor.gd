extends OverworldActorBase

const AnimationServiceScript = preload("res://Globals/ActorAnimationService.gd")
const ShadowScript = preload("res://Nodes/Actor Shadow/ActorShadow.gd")
const MAXIMUM_TRACKED_STEP: float = 256.0

var _previous_position: Vector2 = Vector2.ZERO
var _has_tracked_position := false
# The wagon's directional animation set resolves through the shared registry;
# each directional view supplies its own shadow coverage below.
var animations: Node = null

## Each wagon view has its own ground footprint: diagonal moves use DIAGONAL
## coverage, straight vertical moves use VERTICAL, and horizontal moves keep
## the default HORIZONTAL feet ellipse. Stopping keeps the last animation's
## frame, so the coverage only changes when a new animation starts.
const BODY_SHADOW_ANIMATIONS_DIAGONAL = ["Move Up Side", "Move Down Side"]
const BODY_SHADOW_ANIMATIONS_VERTICAL = ["Move Up", "Move Down"]


func _ready():
	speed = 350
	_previous_position = position
	_has_tracked_position = false
	animations = AnimationServiceScript.new().forActor("Player", "Player Overworld")
	if animations != null:
		animations.name = "Animations"
		add_child(animations)
		_playAnimation("Move Down Side")
	# Drop shadow under the player (see Nodes/Actor Shadow/ActorShadow.gd).
	ShadowScript.attachTo(self)


func get_input():
	var input_direction = Input.get_vector("MOVE_LEFT", "MOVE_RIGHT", "MOVE_UP", "MOVE_DOWN")
	var speed_multiplier := _supply_speed_multiplier()
	velocity = Vector2(
		input_direction.x * speed * speed_multiplier,
		input_direction.y * speed * speed_multiplier / 1.4
	)
	
	if velocity == Vector2(0, 0):
		# Stopping keeps the last animation's frame (the legacy pause).
		if animations != null:
			animations.get_node("AnimationPlayer").pause()
	elif (
		(
			velocity.x < 0 and
			velocity.y < 0
		) or
		(
			velocity.x > 0 and
			velocity.y < 0
		)
	):
		_playAnimation("Move Up Side")
		_setFlip(velocity.x < 0)
	elif (
		(
			velocity.x < 0 and
			velocity.y > 0
		) or
		(
			velocity.x > 0 and
			velocity.y > 0
		)
	):
		_playAnimation("Move Down Side")
		_setFlip(velocity.x < 0)
	elif velocity.y < 0:
		_playAnimation("Move Up")
	elif velocity.y > 0:
		_playAnimation("Move Down")
	elif velocity.x < 0 or velocity.x > 0:
		_playAnimation("Move Side")
		_setFlip(velocity.x < 0)

## Effective wagon speed comes from the single Supply wagon tier lane and never
## drops below the 85% base-speed floor.
func _supply_speed_multiplier() -> float:
	var supplies = get_node_or_null("/root/Supplies")
	if supplies != null and supplies.has_method("getSpeedMultiplier"):
		return maxf(0.85, float(supplies.getSpeedMultiplier()))
	return 1.0


## Plays a registry state without restarting it every physics frame.
## Restarting it every frame would pin the wagon on its first frame.
func _playAnimation(animationName: String) -> void:
	if animations == null:
		return
	var player: AnimationPlayer = animations.get_node("AnimationPlayer")
	if player.current_animation == animationName and player.is_playing():
		_updateShadowCoverage(animationName)
		return
	animations.playAnimation(animationName)
	_updateShadowCoverage(animationName)

func _setFlip(flip: bool) -> void:
	if animations == null:
		return
	animations.get_node("AnimationSprite").set_flip_h(flip)

## Select the shadow geometry that matches the wagon's current view.
func _updateShadowCoverage(animationName: String) -> void:
	var shadow = ShadowScript.findShadow(self)
	if shadow == null:
		return
	if animationName in BODY_SHADOW_ANIMATIONS_DIAGONAL:
		shadow.coverage = ShadowScript.Coverage.DIAGONAL
	elif animationName in BODY_SHADOW_ANIMATIONS_VERTICAL:
		shadow.coverage = ShadowScript.Coverage.VERTICAL
	else:
		shadow.coverage = ShadowScript.Coverage.HORIZONTAL

func _physics_process(_delta):
	get_input()
	move_and_slide()
	if !_has_tracked_position:
		_previous_position = position
		_has_tracked_position = true
		return
	var delta_position: Vector2 = position - _previous_position
	var delta_distance: float = delta_position.length()
	if delta_distance > MAXIMUM_TRACKED_STEP:
		_previous_position = position
		return
	if delta_distance > 0.0:
		OverworldEvents.add_distance(delta_position)
	_previous_position = position


# Called by OverworldEventPopup when the player selects a choice.
# result is the result string defined in the event data.
func process_event_result(result: String) -> void:
	pass
