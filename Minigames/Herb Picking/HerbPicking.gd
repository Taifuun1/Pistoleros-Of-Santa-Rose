extends TextureRect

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
## Seconds the first marker pass needs for one pass across the track.
const CUT_DURATION := 2.0
## Per-cut duration multiplier: every later cut sweeps slightly faster.
const CUT_SPEEDUP := 0.65
const PERFECT_HALF_WIDTH := 0.05
const GOOD_HALF_WIDTH := 0.11
const BAND_MIN := 0.25
const BAND_MAX := 0.85
## Opening pause before the first sweep.
const COUNTDOWN_STEP := 0.33
const START_DELAY := COUNTDOWN_STEP * 1.5
const COUNTDOWN_PULSE := 1.2
const COUNTDOWN_PULSE_TIME := 0.15
## Seconds between a resolved cut and the next sweep.
const INTER_CUT_DELAY := 0.35
## Seconds the completed bar takes to fade with the last hit burst.
const BAR_FADE := 0.3
const COUNT_UP_STEP := 0.05
const COUNT_PULSE_SCALE := 1.15
const COUNT_PULSE_TIME := 0.12
const CUT_FEEDBACK_SCENE = preload("res://Minigames/Herb Picking/CutFeedback.tscn")
const HERB_ICON_SCENE = preload("res://Minigames/Herb Picking/HerbIcon.tscn")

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
## Command accepted; programmatic cuts resolve while this is true.
var _playing := false
## Marker is live. False through the opening pause and between cuts.
var _sweeping := false
var _armRemaining := 0.0
var _firstCutArmed := false
var _countdownDigit := 0
var _emitted := false
var _completed := false
var _resultPresented := false
var _dismissed := false
var _result := {}
var _burstsPlayed := 0
var _herbTexture: Texture2D = null
var _harvestQuantity := 0
var _displayedQuantity := 0
var _countUpComplete := false
var _countUpTween: Tween = null
var _pulseTween: Tween = null

@onready var _title: Label = $Title
@onready var _herbArt: TextureRect = $HerbArt
@onready var _countdown: Label = $Countdown
@onready var _harvestIcons: HFlowContainer = $HarvestIcons
@onready var _harvestCount: Label = $HarvestCount
@onready var _track: ColorRect = $Track
@onready var _goodBand: ColorRect = $Track/GoodBand
@onready var _perfectBand: ColorRect = $Track/PerfectBand
@onready var _markerRect: ColorRect = $Marker
@onready var _hitBurst: CPUParticles2D = $HitBurst
@onready var _cutTimer: Timer = $CutTimer
@onready var _status: Label = $Status
@onready var _prompt: Label = $Prompt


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
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cutTimer.timeout.connect(_startCut)
	if _bands.is_empty():
		_prepareBands()
	_applyHerbPresentation()
	_startCut()


## Seeded band centres: identical configuration -> identical tracks.
func _prepareBands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seedValue
	_bands = []
	for index in CUT_COUNT:
		_bands.append(rng.randf_range(BAND_MIN, BAND_MAX))


func _applyHerbPresentation() -> void:
	var data = load("res://Data/Herbs/HerbData.gd").new()
	var herb: Dictionary = data.getHerb(herbId)
	data.free()
	var texturePath := str(herb.get("closeUpTexture", ""))
	if !texturePath.is_empty() and ResourceLoader.exists(texturePath):
		_herbTexture = load(texturePath)
		_herbArt.texture = _herbTexture
	if !herb.is_empty():
		_title.text = str(herb.get("displayName", herbId))


func _startCut() -> void:
	if _emitted:
		return
	_marker = 0.0
	_playing = true
	_sweeping = true
	_armRemaining = 0.0
	if !_firstCutArmed:
		_firstCutArmed = true
		_sweeping = false
		_armRemaining = START_DELAY
		_showCountdownDigit(3)
	_updateVisuals()


func _process(delta: float) -> void:
	if !_playing:
		return
	if _armRemaining > 0.0:
		_armRemaining = maxf(0.0, _armRemaining - delta)
		if _armRemaining <= 0.0:
			_sweeping = true
			_hideCountdown()
		else:
			var digit := clampi(ceili(_armRemaining / COUNTDOWN_STEP), 1, 3)
			if digit != _countdownDigit:
				_showCountdownDigit(digit)
		return
	_marker = minf(1.0, _marker + delta / _cutDuration())
	_updateVisuals()
	if _marker >= 1.0:
		_resolveCut()


## param: digit int 1-3 shown during the opening pause.
func _showCountdownDigit(digit: int) -> void:
	_countdownDigit = digit
	_countdown.text = str(digit)
	_countdown.visible = true
	_countdown.scale = Vector2.ONE * COUNTDOWN_PULSE
	var tween := create_tween()
	tween.tween_property(_countdown, "scale", Vector2.ONE, COUNTDOWN_PULSE_TIME)


func _hideCountdown() -> void:
	_countdownDigit = 0
	_countdown.visible = false
	_countdown.scale = Vector2.ONE


## Marker pass duration for the current cut; each completed cut shortens it.
func _cutDuration() -> float:
	return CUT_DURATION * pow(CUT_SPEEDUP, _cutIndex)


func _updateVisuals() -> void:
	if _cutIndex >= _bands.size():
		return
	var center: float = _bands[_cutIndex]
	var trackWidth := _track.size.x
	var trackHeight := _track.size.y
	_goodBand.position = Vector2((center - GOOD_HALF_WIDTH) * trackWidth, 0.0)
	_goodBand.size = Vector2(GOOD_HALF_WIDTH * 2.0 * trackWidth, trackHeight)
	_perfectBand.position = Vector2((center - PERFECT_HALF_WIDTH) * trackWidth, 0.0)
	_perfectBand.size = Vector2(PERFECT_HALF_WIDTH * 2.0 * trackWidth, trackHeight)
	_markerRect.position.x = _track.position.x + _marker * trackWidth


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _resultPresented:
			_dismiss()
		elif _canSweep():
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
		if _canSweep():
			_resolveCut()


## Player cuts are ignored while the bar is armed.
func _canSweep() -> bool:
	return _playing and _sweeping and _armRemaining <= 0.0


## One cut: perfect/good/poor by the distance from the seeded band centre.
func _resolveCut() -> void:
	if !_playing or _emitted:
		return
	_playing = false
	_sweeping = false
	_hideCountdown()
	var center: float = _bands[_cutIndex]
	var distance := absf(_marker - center)
	var score := 0
	if distance <= PERFECT_HALF_WIDTH:
		score = 2
	elif distance <= GOOD_HALF_WIDTH:
		score = 1
	_scores.append(score)
	_presentCutFeedback(score)
	_cutIndex += 1
	if _cutIndex >= CUT_COUNT:
		_finish()
		return
	_cutTimer.start()


## Floating quality label from the hit position; scoring hits also burst.
## param: score int 0 poor, 1 good, 2 perfect.
func _presentCutFeedback(score: int) -> void:
	var label: String = ["Poor cut", "Good cut", "Perfect cut"][score]
	var tint: Color = _markerRect.color if score == 0 else (_goodBand.color if score == 1 else _perfectBand.color)
	var hitPoint := Vector2(_markerRect.position.x + _markerRect.size.x / 2.0, _track.position.y - 8.0)
	var feedback = CUT_FEEDBACK_SCENE.instantiate()
	add_child(feedback)
	feedback.init(label, tint, hitPoint)
	if score == 0:
		return
	_hitBurst.position = Vector2(hitPoint.x, _track.position.y + _track.size.y / 2.0)
	_hitBurst.color = tint
	_hitBurst.restart()
	_hitBurst.emitting = true
	_burstsPlayed += 1


func burstCount() -> int:
	return _burstsPlayed


## Fades the completed bar out with the last hit burst before hiding it.
func _fadeBarOut() -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_track, "modulate:a", 0.0, BAR_FADE)
	tween.tween_property(_markerRect, "modulate:a", 0.0, BAR_FADE)
	tween.finished.connect(_hideBar)


func _hideBar() -> void:
	_track.visible = false
	_markerRect.visible = false


## param: quantity int committed herb amount to count up to.
func _startHarvestCountUp(quantity: int) -> void:
	_stopHarvestCountUp()
	_harvestQuantity = quantity
	_displayedQuantity = 0
	_harvestIcons.visible = true
	_harvestCount.visible = true
	_harvestCount.text = "0"
	_countUpComplete = quantity <= 0
	if _countUpComplete:
		_finishHarvestCountUp()
		return
	_countUpTween = create_tween()
	for index in quantity:
		_countUpTween.tween_interval(COUNT_UP_STEP)
		_countUpTween.tween_callback(_advanceHarvestCount)
	_countUpTween.tween_callback(_finishHarvestCountUp)


func _advanceHarvestCount() -> void:
	_displayedQuantity = mini(_displayedQuantity + 1, _harvestQuantity)
	_harvestCount.text = str(_displayedQuantity)
	_addHerbIcon()
	_pulseHarvestCount()


func _addHerbIcon() -> void:
	var icon = HERB_ICON_SCENE.instantiate()
	_harvestIcons.add_child(icon)
	icon.init(_herbTexture)


func _pulseHarvestCount() -> void:
	if _pulseTween != null and _pulseTween.is_valid():
		_pulseTween.kill()
	_harvestCount.scale = Vector2.ONE * COUNT_PULSE_SCALE
	_pulseTween = create_tween()
	_pulseTween.tween_property(_harvestCount, "scale", Vector2.ONE, COUNT_PULSE_TIME)


func _finishHarvestCountUp() -> void:
	_countUpComplete = true
	_harvestCount.text = str(_harvestQuantity)


func isResultPresentationComplete() -> bool:
	if !_countUpComplete:
		return false
	return _pulseTween == null or !_pulseTween.is_running()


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
	_fadeBarOut()
	_hideCountdown()
	_herbArt.visible = false
	_status.text = ""
	_prompt.text = ""
	_startHarvestCountUp(quantity)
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
	_status.text = "Quality %d" % quality
	_prompt.text = "INTERACT to continue"


## Owner refusal: keep the plant available and return control on acknowledgement.
## param: reason String owner failure code.
func presentRefusal(reason: String) -> void:
	if !_completed || _resultPresented || _dismissed:
		return
	_resultPresented = true
	resultRefusal = reason.strip_edges()
	_stopHarvestCountUp()
	_harvestIcons.visible = false
	_harvestCount.visible = false
	_countUpComplete = true
	_status.text = "Harvest unavailable"
	_prompt.text = "INTERACT to continue"


func _stopHarvestCountUp() -> void:
	if _countUpTween != null and _countUpTween.is_valid():
		_countUpTween.kill()
	_countUpTween = null
	if _pulseTween != null and _pulseTween.is_valid():
		_pulseTween.kill()
	_pulseTween = null
	_harvestCount.scale = Vector2.ONE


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
	_sweeping = false
	_armRemaining = 0.0
	_hideCountdown()
	_cutTimer.stop()
	cancelled.emit()
