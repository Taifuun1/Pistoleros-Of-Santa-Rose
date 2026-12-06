extends TextureRect

## Bank Robbery herb-gathering trail minigame (Docs/System Design/Bank Robbery
## Implementation Plan.md, herb trail loop). Picking herbs produces quest-specific
## loot units for the active Trail expedition; the Trail Return converts them into
## Bank Robbery fund units. Nothing is paid when no expedition is active or the
## world is Off Trail, so the minigame cannot feed the fund outside the trail.
##
## The authored herb art lives in `Assets/Quests/` (24x24) with the Golden
## Alexander world sprite in `Assets/Interactables/` (12x12, drawn at 2x).

const SceneReferences = preload("res://Globals/SceneReferences.gd")

const MINIGAME_DURATION := 30.0
const SPAWN_INTERVAL := 1.1
const MAX_HERBS := 5
const HERB_SIZE := Vector2(24, 24)
const HERB_VALUE := 1
## Quest-specific loot tag. The Trail Return routes it to this quest's fund.
const QUEST_ID := "bank_robbery"
const LOOT_SOURCE := "herb_gathering"
## Session score bucket shared with the other gathering minigames.
const SESSION_POINTS_KEY := "Gathering"

const HERB_TEXTURES := [
	"res://Assets/Quests/BeeBalm.png",
	"res://Assets/Quests/StJohnsWort.png",
	"res://Assets/Quests/Yarrow.png",
]
const GOLDEN_ALEXANDER_TEXTURE := "res://Assets/Interactables/GoldenAlexander.png"
const GOLDEN_ALEXANDER_SCALE := 2

var spawnBounds := Rect2(Vector2.ZERO, Vector2(240, 240))
var time_remaining := MINIGAME_DURATION
var game_over := false
var score := 0
var herbs: Array = []
var last_payout: Dictionary = {}

var spawnTimer: Timer
var time_label: Label
var score_label: Label

var _textures: Array[Texture2D] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var boundsSize := size
	if boundsSize.x <= 0 or boundsSize.y <= 0:
		boundsSize = Vector2(240, 240)
	spawnBounds = Rect2(Vector2.ZERO, boundsSize)
	_load_textures()

	time_label = Label.new()
	time_label.position = Vector2(0, 0)
	time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_label.z_index = 10
	add_child(time_label)

	score_label = Label.new()
	score_label.position = Vector2(0, 18)
	score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_label.z_index = 10
	add_child(score_label)

	spawnTimer = Timer.new()
	add_child(spawnTimer)
	spawnTimer.wait_time = SPAWN_INTERVAL
	spawnTimer.timeout.connect(_on_spawn_timer_timeout)
	spawnTimer.start()
	_spawn_herb()
	_update_labels()


func _process(delta: float) -> void:
	if game_over:
		return
	time_remaining = maxf(0.0, time_remaining - delta)
	_update_labels()
	if time_remaining <= 0.0:
		_end_minigame(score)


func _on_spawn_timer_timeout() -> void:
	_spawn_herb()


## Spawns one pickable herb inside the play area. Returns the created control so
## tests can drive collection without mouse input.
func _spawn_herb() -> TextureButton:
	if game_over or herbs.size() >= MAX_HERBS or _textures.is_empty():
		return null
	var herb := TextureButton.new()
	var texture: Texture2D = _textures[randi() % _textures.size()]
	herb.texture_normal = texture
	herb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	herb.custom_minimum_size = HERB_SIZE
	herb.size = HERB_SIZE
	herb.mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := HERB_SIZE * 0.5
	herb.position = Vector2(
		randf_range(spawnBounds.position.x + margin.x, maxf(spawnBounds.position.x + margin.x, spawnBounds.end.x - margin.x)),
		randf_range(spawnBounds.position.y + margin.y, maxf(spawnBounds.position.y + margin.y, spawnBounds.end.y - margin.y))
	)
	herb.pressed.connect(_collect_herb.bind(herb))
	add_child(herb)
	herbs.append(herb)
	return herb


## Collects one herb. Idempotent per herb: a freed target cannot score twice.
func _collect_herb(herb: TextureButton) -> void:
	if game_over or herb == null or !herbs.has(herb):
		return
	herbs.erase(herb)
	score += HERB_VALUE
	if is_instance_valid(herb):
		herb.queue_free()
	_update_labels()


## Ends the round and routes the picked herbs to the active expedition. The
## recording result is kept in `last_payout` so a caller or test can see why a
## payout was refused.
func _end_minigame(points: int) -> Dictionary:
	if game_over:
		return last_payout
	game_over = true
	if spawnTimer != null:
		spawnTimer.stop()
	last_payout = _record_payout(points)
	if time_label != null:
		var recorded := bool(last_payout.get("success", false)) and points > 0
		time_label.text = ("TRAIL RETURN READY! Herbs: %d" if recorded else "Herbs picked: %d") % points
	await get_tree().create_timer(2.0).timeout
	var player_actor := SceneReferences.locationPlayer(self)
	if player_actor != null:
		player_actor.paused = false
	queue_free()
	return last_payout


## Quest-specific payout boundary: only an active expedition records loot, and
## the Trail gate inside TrailExpedition blocks Off-Trail payouts.
func _record_payout(points: int) -> Dictionary:
	if points <= 0:
		return { "success": true, "reason": "empty" }
	Locations.minigamePoints[SESSION_POINTS_KEY] += points
	var result: Dictionary = TrailExpedition.recordLoot(QUEST_ID, points, LOOT_SOURCE)
	if !bool(result.get("success", false)):
		push_warning("HerbGathering: loot not recorded (%s)." % str(result.get("reason", "")))
	return result


func _update_labels() -> void:
	if time_label != null:
		time_label.text = "Time: %d" % int(ceil(time_remaining))
	if score_label != null:
		score_label.text = "Herbs: %d" % score


func _load_textures() -> void:
	_textures = []
	for path in HERB_TEXTURES:
		var texture = load(path)
		if texture is Texture2D:
			_textures.append(texture)
	var golden = load(GOLDEN_ALEXANDER_TEXTURE)
	if golden is Texture2D:
		_textures.append(_scaled_texture(golden, GOLDEN_ALEXANDER_SCALE))


## Nearest-neighbour scale keeps the authored pixel art crisp at 2x.
func _scaled_texture(texture: Texture2D, factor: int) -> Texture2D:
	var image := texture.get_image()
	if image == null or image.is_empty():
		return texture
	image.resize(image.get_width() * factor, image.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
