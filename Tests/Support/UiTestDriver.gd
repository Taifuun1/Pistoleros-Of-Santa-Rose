extends RefCounted

## Small helpers for real headless UI input and bounded observable waits.
## Input events go through Godot's pipeline so hit-testing, disabled controls,
## focus traversal and input consumption are exercised rather than bypassed.

static var lastWaitError := ""


static func click(tree: SceneTree, control: Control) -> void:
	if control == null or !control.is_inside_tree():
		lastWaitError = "cannot click a control outside the scene tree"
		return
	await tree.process_frame
	await tree.process_frame
	var position := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = Vector2.ZERO
	Input.parse_input_event(motion)
	await tree.process_frame
	var press := InputEventMouseButton.new()
	press.position = position
	press.global_position = position
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await tree.process_frame
	var release := InputEventMouseButton.new()
	release.position = position
	release.global_position = position
	release.button_index = MOUSE_BUTTON_LEFT
	release.button_mask = 0
	release.pressed = false
	Input.parse_input_event(release)
	await tree.process_frame


static func action(tree: SceneTree, actionName: String) -> void:
	var press := InputEventAction.new()
	press.action = actionName
	press.pressed = true
	press.strength = 1.0
	Input.parse_input_event(press)
	await tree.process_frame
	var release := InputEventAction.new()
	release.action = actionName
	release.pressed = false
	Input.parse_input_event(release)
	await tree.process_frame


static func key(tree: SceneTree, keycode: int) -> void:
	var press := InputEventKey.new()
	press.keycode = keycode
	press.physical_keycode = keycode
	press.pressed = true
	Input.parse_input_event(press)
	await tree.process_frame
	var release := InputEventKey.new()
	release.keycode = keycode
	release.physical_keycode = keycode
	release.pressed = false
	Input.parse_input_event(release)
	await tree.process_frame


static func waitUntil(tree: SceneTree, predicate: Callable, timeoutMs := 5000) -> bool:
	lastWaitError = ""
	var deadline := Time.get_ticks_msec() + timeoutMs
	var attempts := 0
	while Time.get_ticks_msec() < deadline:
		attempts += 1
		var result = predicate.call()
		if result is bool and result:
			return true
		await tree.process_frame
	lastWaitError = "condition remained false for %dms after %d frames" % [timeoutMs, attempts]
	return false


static func visibleInViewport(control: Control, viewport: Rect2) -> bool:
	return control != null and control.is_inside_tree() and control.is_visible_in_tree() and viewport.encloses(control.get_global_rect())
