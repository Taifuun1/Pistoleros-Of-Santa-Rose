extends Node

## Scene-run validation for the B4 particle explosion
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, B4).
## The effect is the cutscene particle contract: silent until restarted, layered
## emitters, one `finished` per burst and replayable without new art.

const EffectScene = preload("res://Nodes/Effects/ExplosionEffect.tscn")

var failures := 0


func _ready() -> void:
	await _run()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	print("--- Explosion effect ---")
	var effect = EffectScene.instantiate()
	add_child(effect)
	await get_tree().process_frame
	_check(!effect.isEmitting(), "the effect starts silent")
	_check(effect.emitterCount() >= 4, "the effect builds multiple particle layers")
	var emitters := 0
	var additive := 0
	var textured := 0
	var oneShot := 0
	for child in effect.get_children():
		if !(child is CPUParticles2D):
			continue
		emitters += 1
		if child.texture != null:
			textured += 1
		if child.one_shot:
			oneShot += 1
		if child.material is CanvasItemMaterial and child.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
			additive += 1
	_check(emitters >= 4, "every layer is a CPUParticles2D emitter")
	_check(textured == emitters, "every layer has a generated soft texture")
	_check(additive >= 2, "fire/spark/flash layers use additive blending")
	_check(oneShot == emitters, "every layer is a one-shot burst")

	var finished := [0]
	effect.finished.connect(func(): finished[0] += 1)
	effect.restart()
	var emittingLayers := 0
	for child in effect.get_children():
		if child is CPUParticles2D and child.emitting:
			emittingLayers += 1
	_check(effect.isEmitting(), "restart() starts the burst")
	_check(emittingLayers == emitters, "restart() starts every layer")
	_check(await _waitForFinished(finished, 1, effect.burstDuration() + 1.0), "the first burst completes within its duration")
	_check(finished[0] == 1, "exactly one finished signal lands for the first burst, got %d" % finished[0])
	_check(!effect.isEmitting(), "the effect reports silent after the first burst")
	effect.restart()
	_check(effect.isEmitting(), "a second restart re-arms and starts a new burst")
	_check(await _waitForFinished(finished, 2, effect.burstDuration() + 1.0), "the second burst completes within its duration")
	_check(finished[0] == 2, "exactly one finished signal lands for the second burst, got %d" % finished[0])
	_check(!effect.isEmitting(), "the effect reports silent after the second burst")

	effect.emitting = true
	await get_tree().process_frame
	_check(effect.isEmitting(), "the cutscene emitting setter starts the burst")
	effect.emitting = false
	_check(!effect.isEmitting(), "the cutscene emitting setter stops the burst")
	await get_tree().create_timer(effect.burstDuration() + 0.2).timeout
	_check(finished[0] == 2, "a manual stop does not emit an extra finished signal, got %d" % finished[0])
	effect.queue_free()
	await get_tree().process_frame


func _waitForFinished(counter: Array, target: int, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while counter[0] < target and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return counter[0] >= target


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
