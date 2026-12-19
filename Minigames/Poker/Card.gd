extends TextureRect

signal reveal_finished

const FACE_DOWN_TEXTURE: Texture2D = preload("res://Assets/Cards/CardBackRed.png")
const FACE_TEXTURE_PATH := "res://Assets/Cards/Card{cardName}.png"
const REVEAL_TURN_DURATION := 0.18

var card: Dictionary = {}
var endPosition := Vector2.ZERO
var duration := 0.15
var faceDown := false
var revealTween: Tween
var _backTexture: Texture2D = FACE_DOWN_TEXTURE

func init(cardData: Dictionary, isFaceDown: bool, cardEndPosition: Vector2, cardDuration: float, backTexture = null) -> void:
	if revealTween != null and revealTween.is_valid():
		revealTween.kill()
	revealTween = null
	scale = Vector2.ONE
	card = cardData
	faceDown = isFaceDown
	endPosition = cardEndPosition
	duration = cardDuration
	_backTexture = backTexture if backTexture is Texture2D else FACE_DOWN_TEXTURE
	texture = _backTexture if faceDown else load(_faceTexturePath())
	hide()

## Turns a face-down card face up. Does nothing for cards already face up.
func reveal() -> void:
	if not faceDown:
		return
	faceDown = false
	texture = load(_faceTexturePath())
	_playRevealTurn()


func isRevealAnimating() -> bool:
	return revealTween != null and revealTween.is_valid() and revealTween.is_running()


func _playRevealTurn() -> void:
	if revealTween != null and revealTween.is_valid():
		revealTween.kill()
	if not is_inside_tree():
		scale = Vector2.ONE
		return
	pivot_offset = size * 0.5
	scale = Vector2(0.08, 1.0)
	revealTween = create_tween()
	revealTween.set_trans(Tween.TRANS_QUAD)
	revealTween.set_ease(Tween.EASE_OUT)
	revealTween.tween_property(self, "scale:x", 1.0, REVEAL_TURN_DURATION)
	revealTween.tween_callback(func() -> void: reveal_finished.emit())


func _faceTexturePath() -> String:
	return FACE_TEXTURE_PATH.format({ "cardName": card.name.replace(" ", "") })
