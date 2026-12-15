extends Node2D

## Layered particle explosion for staged cutscene beats
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, B4).
##
## The cutscene particle shot requires only `restart()` and `emitting`; this node
## builds its own emitters, so no explosion art or per-stage particle setup is
## needed. Swap the emitter tuning here when authored explosion art arrives.

signal finished

const FIREBALL_LIFETIME := 0.45
const SPARK_LIFETIME := 0.85
const SMOKE_LIFETIME := 1.4
const DEBRIS_LIFETIME := 0.95
const FLASH_LIFETIME := 0.16
## Tail after the longest emitter so `finished` lands after the last particle.
const TAIL := 0.1
const SOFT_TEXTURE_SIZE := 64

## Cutscene contract: the particle shot sets this true/false.
var emitting: bool:
	get:
		return _emitting
	set(value):
		if value == _emitting and _built:
			return
		_emitting = value
		if !is_inside_tree():
			return
		_buildIfNeeded()
		if value:
			_restartEmitters()
		else:
			_stopEmitters()

var _emitting := false
var _built := false
var _remaining := 0.0
var _emitters: Array[CPUParticles2D] = []
var _soft_texture: Texture2D = null


func _ready() -> void:
	_buildIfNeeded()
	if _emitting:
		_restartEmitters()


## Replays the whole burst. Safe to call on a node that is already emitting.
func restart() -> void:
	_buildIfNeeded()
	_emitting = true
	_restartEmitters()


func isEmitting() -> bool:
	return _emitting


## Total runtime of one burst, used by blocking shots and tests.
func burstDuration() -> float:
	return SMOKE_LIFETIME + TAIL


func emitterCount() -> int:
	_buildIfNeeded()
	return _emitters.size()


func _restartEmitters() -> void:
	for emitter in _emitters:
		emitter.restart()
		emitter.emitting = true
	_remaining = burstDuration()
	set_process(true)


func _stopEmitters() -> void:
	for emitter in _emitters:
		emitter.emitting = false
	_remaining = 0.0
	set_process(false)


func _process(delta: float) -> void:
	if _remaining <= 0.0:
		set_process(false)
		return
	_remaining -= delta
	if _remaining > 0.0:
		return
	_emitting = false
	for emitter in _emitters:
		emitter.emitting = false
	set_process(false)
	finished.emit()


func _buildIfNeeded() -> void:
	if _built:
		return
	_built = true
	_soft_texture = _makeSoftTexture()
	_emitters = [
		_makeSmoke(),
		_makeFireball(),
		_makeSparks(),
		_makeDebris(),
		_makeFlash(),
	]
	for emitter in _emitters:
		add_child(emitter)


func _makeSmoke() -> CPUParticles2D:
	var emitter := _makeEmitter({
		"name": "Smoke",
		"amount": 18,
		"lifetime": SMOKE_LIFETIME,
		"velocity_min": 18.0,
		"velocity_max": 46.0,
		"spread": 70.0,
		"gravity": Vector2(0, -6),
		"scale_min": 7.0,
		"scale_max": 11.0,
		"z_index": -1,
		"additive": false,
	})
	emitter.scale_amount_curve = _growthCurve(0.35, 1.5)
	emitter.color_ramp = _colorRamp([
		{ "offset": 0.0, "color": Color(0.22, 0.20, 0.19, 0.85) },
		{ "offset": 0.55, "color": Color(0.30, 0.28, 0.26, 0.55) },
		{ "offset": 1.0, "color": Color(0.36, 0.34, 0.32, 0.0) },
	])
	return emitter


func _makeFireball() -> CPUParticles2D:
	var emitter := _makeEmitter({
		"name": "Fireball",
		"amount": 26,
		"lifetime": FIREBALL_LIFETIME,
		"velocity_min": 60.0,
		"velocity_max": 170.0,
		"spread": 180.0,
		"gravity": Vector2(0, 40),
		"damping": 70.0,
		"scale_min": 8.0,
		"scale_max": 16.0,
		"additive": true,
	})
	emitter.scale_amount_curve = _growthCurve(1.25, 0.2)
	emitter.color_ramp = _colorRamp([
		{ "offset": 0.0, "color": Color(1.0, 0.98, 0.85, 1.0) },
		{ "offset": 0.25, "color": Color(1.0, 0.83, 0.35, 0.95) },
		{ "offset": 0.6, "color": Color(0.95, 0.45, 0.12, 0.8) },
		{ "offset": 1.0, "color": Color(0.45, 0.16, 0.05, 0.0) },
	])
	return emitter


func _makeSparks() -> CPUParticles2D:
	var emitter := _makeEmitter({
		"name": "Sparks",
		"amount": 22,
		"lifetime": SPARK_LIFETIME,
		"velocity_min": 210.0,
		"velocity_max": 380.0,
		"spread": 180.0,
		"gravity": Vector2(0, 260),
		"damping": 20.0,
		"scale_min": 2.0,
		"scale_max": 3.0,
		"align_y": true,
		"z_index": 1,
		"additive": true,
	})
	emitter.color_ramp = _colorRamp([
		{ "offset": 0.0, "color": Color(1.0, 1.0, 0.9, 1.0) },
		{ "offset": 0.4, "color": Color(1.0, 0.82, 0.35, 0.95) },
		{ "offset": 1.0, "color": Color(0.9, 0.3, 0.1, 0.0) },
	])
	return emitter


func _makeDebris() -> CPUParticles2D:
	var emitter := _makeEmitter({
		"name": "Debris",
		"amount": 10,
		"lifetime": DEBRIS_LIFETIME,
		"velocity_min": 140.0,
		"velocity_max": 250.0,
		"spread": 180.0,
		"gravity": Vector2(0, 420),
		"scale_min": 2.0,
		"scale_max": 4.0,
	})
	emitter.color_ramp = _colorRamp([
		{ "offset": 0.0, "color": Color(0.35, 0.26, 0.18, 1.0) },
		{ "offset": 0.7, "color": Color(0.26, 0.19, 0.14, 0.9) },
		{ "offset": 1.0, "color": Color(0.2, 0.15, 0.11, 0.0) },
	])
	return emitter


func _makeFlash() -> CPUParticles2D:
	var emitter := _makeEmitter({
		"name": "Flash",
		"amount": 6,
		"lifetime": FLASH_LIFETIME,
		"velocity_min": 0.0,
		"velocity_max": 0.0,
		"spread": 180.0,
		"gravity": Vector2.ZERO,
		"scale_min": 90.0,
		"scale_max": 130.0,
		"z_index": 2,
		"additive": true,
	})
	emitter.scale_amount_curve = _growthCurve(1.0, 0.4)
	emitter.color_ramp = _colorRamp([
		{ "offset": 0.0, "color": Color(1.0, 1.0, 0.95, 0.95) },
		{ "offset": 0.6, "color": Color(1.0, 0.9, 0.6, 0.5) },
		{ "offset": 1.0, "color": Color(1.0, 0.85, 0.5, 0.0) },
	])
	return emitter



## Uniform one-shot emitter construction; per-layer tuning stays in the makers.
func _makeEmitter(config: Dictionary) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.name = str(config.get("name", "Particles"))
	emitter.emitting = false
	emitter.one_shot = true
	emitter.explosiveness = 1.0
	emitter.amount = int(config.get("amount", 16))
	emitter.lifetime = float(config.get("lifetime", 0.5))
	emitter.direction = Vector2.UP
	emitter.spread = float(config.get("spread", 180.0))
	emitter.gravity = config.get("gravity", Vector2.ZERO)
	emitter.initial_velocity_min = float(config.get("velocity_min", 0.0))
	emitter.initial_velocity_max = float(config.get("velocity_max", 0.0))
	emitter.damping_min = float(config.get("damping", 0.0))
	emitter.damping_max = float(config.get("damping", 0.0))
	emitter.scale_amount_min = float(config.get("scale_min", 2.0))
	emitter.scale_amount_max = float(config.get("scale_max", 2.0))
	emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	emitter.emission_sphere_radius = 5.0
	emitter.particle_flag_align_y = bool(config.get("align_y", false))
	emitter.z_index = int(config.get("z_index", 0))
	emitter.texture = _soft_texture
	if bool(config.get("additive", false)):
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		emitter.material = material
	return emitter


## Soft round falloff shared by every layer; generated so the effect needs no art.
func _makeSoftTexture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.65),
		Color(1, 1, 1, 0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = SOFT_TEXTURE_SIZE
	texture.height = SOFT_TEXTURE_SIZE
	return texture


func _colorRamp(stops: Array) -> Gradient:
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for value in stops:
		var stop: Dictionary = value
		offsets.append(float(stop.get("offset", 0.0)))
		colors.append(stop.get("color", Color.WHITE))
	gradient.offsets = offsets
	gradient.colors = colors
	return gradient


func _growthCurve(start: float, end: float) -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, start))
	curve.add_point(Vector2(1.0, end))
	return curve

