@tool
extends "res://Nodes/Interaction/LocationInteractable.gd"

## Interactive vendor character (Docs/System Design/Iterative/Location Vendors
## Implementation.md). The actor persists in the room and only opens the
## persistent VendorMenu on interaction.

const AnimationServiceScript = preload("res://Globals/ActorAnimationService.gd")

@export var vendorId := ""
## Actor-animation registry id (`Data/Actors/ActorAnimationRegistry.gd`) whose
## default idle is played as the vendor's sprite. Empty keeps the scene's shared
## placeholder texture, so vendors without authored art are unchanged.
## param: String
@export var animationId := "":
	set(value):
		animationId = value
		_applyAnimation()
## Mirrors the vendor's sprite horizontally so a shopkeeper authored facing one
## way can face the other direction in a room.
## param: bool
@export var flipSprite := false:
	set(value):
		flipSprite = value
		_applyFlip()
## Offset from the vendor to the activation tile. The vendor stands behind a
## counter, so the player talks to them over it: (24, 12) is two iso tiles toward
## the bottom-right and (-24, 12) mirrors that to the bottom-left.
## param: Vector2
@export var interactionOffset := Vector2(24, 12):
	set(value):
		interactionOffset = value
		_applyInteractionOffset()
## Optional floating-icon override, matching the exterior door's kind icon.
@export var iconTexture: Texture2D:
	set(value):
		iconTexture = value
		_applyIcon()


func _ready() -> void:
	if Engine.is_editor_hint():
		_applyFlip()
		_applyInteractionOffset()
		return
	super()
	_applyIcon()
	_applyAnimation()
	_applyInteractionOffset()


func activate() -> void:
	if !canActivate():
		return
	if !HelperFunctions.openVendor(vendorId):
		return
	activated.emit(self)


func _applyIcon() -> void:
	if Engine.is_editor_hint() or iconTexture == null:
		return
	var floating = get_node_or_null("FloatingIcon")
	if floating != null:
		floating.icon = iconTexture


## Builds the exported idle from the animation registry and hides the
## placeholder sprite. Re-applying frees the previous runtime so an inspector
## change never stacks two sprites.
func _applyAnimation() -> void:
	if Engine.is_editor_hint() or !is_inside_tree():
		return
	var placeholder = get_node_or_null("Sprite2D")
	var previous = get_node_or_null("Animation")
	if previous != null:
		previous.free()
	if animationId == "":
		if placeholder != null:
			placeholder.visible = true
		_applyFlip()
		return
	var service = AnimationServiceScript.new()
	var animation = service.forActor("NPCs", animationId)
	if animation == null:
		_applyFlip()
		return
	if placeholder != null:
		placeholder.visible = false
	var idle: String = service.registry.defaultIdleFor(animationId)
	add_child(animation)
	# Keep the icon above the character: the animation replaces the placeholder
	# sprite slot rather than drawing over the later-added FloatingIcon.
	move_child(animation, 0)
	animation.initAnimations(idle)
	animation.playAnimation(idle)
	_applyFlip()


func _applyFlip() -> void:
	var placeholder = get_node_or_null("Sprite2D")
	if placeholder is Sprite2D:
		(placeholder as Sprite2D).flip_h = flipSprite
	var sprite = get_node_or_null("Animation/AnimationSprite")
	if sprite is AnimatedSprite2D:
		(sprite as AnimatedSprite2D).flip_h = flipSprite


func _applyInteractionOffset() -> void:
	var shape = get_node_or_null("CollisionShape2D")
	if shape is CollisionShape2D:
		(shape as CollisionShape2D).position = interactionOffset
