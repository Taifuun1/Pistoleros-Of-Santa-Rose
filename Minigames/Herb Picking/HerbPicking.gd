extends Control

## Clean Cut herb-picking minigame
## (Docs/System Design/Iterative/Generated Location Polish.md §12.2, §13).
##
## Four cuts on a seeded timing band. The minigame owns presentation, timing,
## input and the bounded result only: it never touches Party, quest funds,
## inventory or expedition state. The owner of the source commits the result and
## the depletion in one command.

signal finished(result: Dictionary)
signal cancelled
## One-shot acknowledgement after the owner accepted/refused the completed
## result. Only this signal closes the overlay and resumes the player.
signal resultDismissed

const CUT_COUNT := 4
## Seconds the marker needs for one pass across the track.
const CUT_DURATION := 2.4
const PERFECT_HALF_WIDTH := 0.05
const GOOD_HALF_WIDTH := 0.11
const BAND_MIN := 0.2
const BAND_MAX := 0.8
const TRACK_LEFT := 20.0
const TRACK_WIDTH := 200.0
const TRACK_TOP := 168.0
const TRACK_HEIGHT := 12.0
const PANEL_SIZE := Vector2(240, 240)

var sourceId := ""
var sessionId := ""
var herbId := "golden_alexander"
var questId := ""
var baseYield := 4
var maximumQualityBonus := 8
var seedValue := 0
## Owner refusal reason shown on the held result, or "" after an accepted result.
var resultRefusal := ""

var _bands: Array = []
var _scores: Array = []
var _cutIndex := 0
var _marker := 0.0
var _playing := false
var _emitted := false
var _completed := false
var _resultPresented := false
var _dismissed := false
var _result := {}

var _title: Label
var _herbArt: TextureRect
var _track: ColorRect
var _band: ColorRect
var _markerRect: ColorRect
var _status: Label
var _progress: Label


## Stores the launch configuration. Called before the overlay enters the tree.
func configure(config: Dictionary) -> void:
	sourceId = str(config.get("sourceId", ""))
	sessionId = str(config.get("sessionId", ""))
	herbId = str(config.get("herbId", "golden_alexander"))
	questId = str(config.get("questId", ""))
	baseYield = maxi(1, int(config.get("baseYield", 4)))
	maximumQualityBonus = maxi(0, int(config.get("maximumQualityBonus", 8)))
	seedValue = int(config.get("seed", 0))
	_bands = []
	_prepareBands()


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_buildUi()
	if _bands.is_empty():
		_prepareBands()
	_startCut()


## Seeded band centres: identical configuration -> identical tracks.
func _prepareBands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seedValue
	_bands = []
	for index in CUT_COUNT:
		_bands.append(rng.randf_range(BAND_MIN, BAND_MAX))


func _buildUi() -> void:
	var panel := ColorRect.new()
	panel.color = Color(0.10, 0.08, 0.06, 0.96)
	panel.size = PANEL_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	_title = Label.new()
	_title.text = "Clean Cut"
	_title.position = Vector2(16, 10)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)

	_herbArt = TextureRect.new()
	_herbArt.position = Vector2(84, 36)
	_herbArt.size = Vector2(72, 72)
	_herbArt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_herbArt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_herbArt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_herbArt)

	_track = ColorRect.new()
	_track.color = Color(0.24, 0.20, 0.16)
	_track.position = Vector2(TRACK_LEFT, TRACK_TOP)
	_track.size = Vector2(TRACK_WIDTH, TRACK_HEIGHT)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_track)

	_band = ColorRect.new()
	_band.color = Color(0.55, 0.75, 0.35)
	_band.position = Vector2(TRACK_LEFT, TRACK_TOP)
	_band.size = Vector2(20, TRACK_HEIGHT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)

	_markerRect = ColorRect.new()
	_markerRect.color = Color(0.95, 0.85, 0.45)
	_markerRect.position = Vector2(TRACK_LEFT, TRACK_TOP - 4)
	_markerRect.size = Vector2(3, TRACK_HEIGHT + 8)
	_markerRect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_markerRect)

	_status = Label.new()
	_status.position = Vector2(16, 194)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status)

	_progress = Label.new()
	_progress.position = Vector2(16, 214)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_progress)

	var data = load("res://Data/Herbs/HerbData.gd").new()
	var herb: Dictionary = data.getHerb(herbId)
	data.free()
	var texturePath := str(herb.get("closeUpTexture", ""))
	if !texturePath.is_empty() and ResourceLoader.exists(texturePath):
		_herbArt.texture = load(texturePath)
	if !herb.is_empty():
		_title.text = "Clean Cut - %s" % str(herb.get("displayName", herbId))



func _startCut() -> void:
	if _emitted:
		return
	_marker = 0.0
	_playing = true
	_updateVisuals()
	_status.text = "Click or press INTERACT inside the band"


func _process(delta: float) -> void:
	if !_playing:
		return
	_marker = minf(1.0, _marker + delta / CUT_DURATION)
	_updateVisuals()
	if _marker >= 1.0:
		_resolveCut()


func _updateVisuals() -> void:
	if _cutIndex >= _bands.size():
		return
	var center: float = _bands[_cutIndex]
	_band.position.x = TRACK_LEFT + (center - GOOD_HALF_WIDTH) * TRACK_WIDTH
	_band.size.x = GOOD_HALF_WIDTH * 2.0 * TRACK_WIDTH
	_markerRect.position.x = TRACK_LEFT + _marker * TRACK_WIDTH
	_progress.text = "Cut %d of %d" % [_cutIndex + 1, CUT_COUNT]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _resultPresented:
			_dismiss()
		else:
			_resolveCut()


func _unhandled_input(event: InputEvent) -> void:
	if _completed:
		if event.is_action_pressed("ui_cancel") or (event.is_action_pressed("INTERACT") and !event.is_echo()):
			get_viewport().set_input_as_handled()
			_dismiss()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
		return
	if event.is_action_pressed("INTERACT") and !event.is_echo():
		get_viewport().set_input_as_handled()
		_resolveCut()


## One cut: perfect/good/poor by the distance from the seeded band centre.
func _resolveCut() -> void:
	if !_playing or _emitted:
		return
	_playing = false
	var center: float = _bands[_cutIndex]
	var distance := absf(_marker - center)
	var score := 0
	if distance <= PERFECT_HALF_WIDTH:
		score = 2
	elif distance <= GOOD_HALF_WIDTH:
		score = 1
	_scores.append(score)
	_status.text = ["Poor cut", "Good cut", "Perfect cut"][score]
	_cutIndex += 1
	if _cutIndex >= CUT_COUNT:
		_finish()
		return
	get_tree().create_timer(0.35).timeout.connect(_startCut, CONNECT_ONE_SHOT)


func _finish() -> void:
	if _emitted:
		return
	_emitted = true
	_completed = true
	_playing = false
	var quality := 0
	for score in _scores:
		quality += int(score)
	quality = mini(quality, maximumQualityBonus)
	var quantity := baseYield + quality
	_result = {
		"sourceId": sourceId,
		"sessionId": sessionId,
		"herbId": herbId,
		"questId": questId,
		"quality": quality,
		"quantity": quantity,
		"resultSeed": seedValue,
	}
	_track.visible = false
	_band.visible = false
	_markerRect.visible = false
	_status.text = "Quality %d - %d units" % [quality, quantity]
	_progress.text = "Finalizing harvest..."
	finished.emit(_result)


## Owner acceptance: hold the readable bounded result until acknowledgement.
## param: result Dictionary returned by the owner commit.
func presentResult(result: Dictionary) -> void:
	if !_completed || _resultPresented || _dismissed:
		return
	_resultPresented = true
	resultRefusal = ""
	var quality := int(result.get("quality", _result.get("quality", 0)))
	var quantity := int(result.get("quantity", _result.get("quantity", 0)))
	_status.text = "Quality %d - %d units" % [quality, quantity]
	_progress.text = "INTERACT to continue"


## Owner refusal: keep the plant available and return control on acknowledgement.
## param: reason String owner failure code.
func presentRefusal(reason: String) -> void:
	if !_completed || _resultPresented || _dismissed:
		return
	_resultPresented = true
	resultRefusal = reason.strip_edges()
	_status.text = "Harvest unavailable"
	_progress.text = "INTERACT to continue"


func _dismiss() -> void:
	if !_completed || !_resultPresented || _dismissed:
		return
	_dismissed = true
	resultDismissed.emit()


## Cancelling before completion consumes nothing; the owner closes the overlay.
func cancel() -> void:
	if _emitted:
		return
	_emitted = true
	_playing = false
	cancelled.emit()

