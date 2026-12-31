extends SceneTree

## Verifies that the vertical slice's gameplay actions accept both keyboard and
## standard controller input. Run as a headless script because the bindings live
## in project settings, not scene nodes.

const MOVEMENT_ACTIONS := {
	"MOVE_UP": [11, 1, -1.0],
	"MOVE_DOWN": [12, 1, 1.0],
	"MOVE_LEFT": [13, 0, -1.0],
	"MOVE_RIGHT": [14, 0, 1.0],
}

var failures := 0


func _init() -> void:
	for action in MOVEMENT_ACTIONS:
		var buttonIndex: int = MOVEMENT_ACTIONS[action][0]
		var axisIndex: int = MOVEMENT_ACTIONS[action][1]
		var direction: float = MOVEMENT_ACTIONS[action][2]
		_check_has_action(action)
		_check(_has_joystick_motion(action, axisIndex, direction), "%s accepts left-stick axis %d in direction %s" % [action, axisIndex, str(direction)])
		_check(_has_joystick_button(action, buttonIndex), "%s accepts D-pad button %d" % [action, buttonIndex])
	_check_has_action("INTERACT")
	_check(_has_joystick_button("INTERACT", 0), "INTERACT accepts the controller A button")
	_check_has_action("TOGGLE_JOURNAL")
	_check(_has_joystick_button("TOGGLE_JOURNAL", 6), "TOGGLE_JOURNAL accepts the controller Start button")
	_check_has_action("TOGGLE_LOCATION_MAP")
	_check(_has_joystick_button("TOGGLE_LOCATION_MAP", 7), "TOGGLE_LOCATION_MAP accepts the controller button 7")
	_check(_has_key("TOGGLE_LOCATION_MAP", KEY_M), "TOGGLE_LOCATION_MAP accepts the M key")
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if !condition:
		failures += 1
		printerr("CHECK FAILED: ", message)


func _check_has_action(action: String) -> void:
	_check(InputMap.has_action(action), "%s is registered" % action)
	var hasKeyboard := false
	var hasController := false
	for event in InputMap.action_get_events(action):
		hasKeyboard = hasKeyboard or event is InputEventKey
		hasController = hasController or event is InputEventJoypadButton or event is InputEventJoypadMotion
	_check(hasKeyboard, "%s has a keyboard binding" % action)
	_check(hasController, "%s has a controller binding" % action)


func _has_joystick_button(action: String, buttonIndex: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and int(event.button_index) == buttonIndex:
			return true
	return false


func _has_joystick_motion(action: String, axisIndex: int, direction: float) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion and int(event.axis) == axisIndex and signf(event.axis_value) == signf(direction):
			return true
	return false


func _has_key(action: String, keycode: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (int(event.physical_keycode) == keycode or int(event.keycode) == keycode):
			return true
	return false
