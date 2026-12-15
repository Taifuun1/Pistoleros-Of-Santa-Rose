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
	await get_tree().process_frame
	effect.restart()
	_check(effect.isEmitting(), "a second restart replays the burst")
	await get_tree().create_timer(effect.burstDuration() + 0.4).timeout
	_check(finished[0] == 1, "exactly one finished signal lands per burst, got %d" % finished[0])
	_check(!effect.isEmitting(), "the effect reports silent after the burst")

	effect.emitting = true
	await get_tree().process_frame
	_check(effect.isEmitting(), "the cutscene emitting setter starts the burst")
	effect.emitting = false
	_check(!effect.isEmitting(), "the cutscene emitting setter stops the burst")
	_check(finished[0] == 1, "a manual stop does not emit finished")
	effect.queue_free()
	await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
