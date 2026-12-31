extends SceneTree

## Headless validation for the cutscene dialog layout (UI/Dialog/Dialog.tscn):
## the speaker column keeps the icon's fixed width and full speaker name,
## the text area fits its content without clipping, and a line is shown as authored.
## Run with: godot --headless --script res://Tests/TestDialogLayout.gd

const DialogScene = preload("res://UI/Dialog/Dialog.tscn")
## A line that wraps to three rows at the dialog's text width.
const THREE_LINE_TEXT := "You folk remind me of people I hear about every so often. Five people, all different types and backgrounds. Lots of stories going around of a gang like that."

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("\n--- Dialog layout ---")
	var dialog = DialogScene.instantiate()
	root.add_child(dialog)
	for _i in 3:
		await process_frame

	var speaker: VBoxContainer = dialog.get_node("DialogBackground/MarginContainer/HBoxContainer/Speaker")
	var speakerLabel: Label = speaker.get_node("SpeakerLabel")
	var icon: TextureRect = speaker.get_node("Icon")
	var inset: MarginContainer = dialog.get_node("DialogBackground/MarginContainer/HBoxContainer/TextInset")
	var body: RichTextLabel = dialog.get_node("DialogBackground/MarginContainer/HBoxContainer/TextInset/Text")
	var lineHeight: float = body.get_theme_font("normal_font").get_height(body.get_theme_font_size("normal_font_size"))
	_check(inset.get_theme_constant("margin_left") > 0, "the text keeps a left inset for the font's overhang")
	_check(not body.clip_contents, "the text is not clipped by its own rect")

	dialog.setDialog(THREE_LINE_TEXT, "Morrison")
	for _i in 4:
		await process_frame

	_check(speaker.visible and speakerLabel.text == "Morrison", "the speaker name is shown")
	_check(speaker.custom_minimum_size.x > 0.0 and is_equal_approx(speaker.size.x, speaker.custom_minimum_size.x),
		"the speaker column keeps its fixed width (size %s, fixed %s)" % [speaker.size.x, speaker.custom_minimum_size.x])
	_check(speakerLabel.clip_text, "an overlong name is clipped instead of widening the column")
	_check(icon.custom_minimum_size == Vector2(48, 48), "the icon slot reserves 48x48")
	_check(icon.size_flags_horizontal == Control.SIZE_SHRINK_BEGIN, "the icon is aligned left in the column")
	_check(icon.expand_mode == TextureRect.EXPAND_IGNORE_SIZE
		and icon.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"the icon keeps its aspect instead of stretching")
	_check(speaker.get_global_rect().end.x <= body.get_global_rect().position.x,
		"the speaker sits beside the text, not above it")
	_check(body.size.y > 0.0, "the text area has a positive layout height")
	_check(body.get_content_height() <= body.size.y + 0.5,
		"the wrapped text fits without clipping (content %s, height %s)" % [body.get_content_height(), body.size.y])
	var dialogBackground: Control = dialog.get_node("DialogBackground")
	_check(dialogBackground.get_global_rect().encloses(body.get_global_rect()),
		"the text area stays inside the dialog background")
	_check(body.get_parsed_text() == THREE_LINE_TEXT, "the line is shown exactly as authored")
	_check(dialogBackground.get_global_rect().encloses(speaker.get_global_rect()), "the speaker column stays inside the dialog background")

	var firstBodyRect := body.get_global_rect()
	var firstNameWidth: float = speaker.size.x
	dialog.setDialog(THREE_LINE_TEXT, "Wyatt Garrett")
	for _i in 4:
		await process_frame
	_check(speakerLabel.text == "Wyatt Garrett", "the full speaker name is set, got '%s'" % speakerLabel.text)
	_check(is_equal_approx(speaker.size.x, firstNameWidth),
		"a longer name does not widen the column (%s -> %s)" % [firstNameWidth, speaker.size.x])
	_check(body.get_global_rect() == firstBodyRect,
		"a longer name does not move the text column (%s -> %s)" % [firstBodyRect, body.get_global_rect()])
	_check(speaker.size.x >= icon.custom_minimum_size.x, "the column is at least as wide as the icon slot")

	dialog.setDialog("It's just us.", "")
	for _i in 4:
		await process_frame
	_check(not speaker.visible, "an empty speaker hides the column")
	_check(body.size.x > firstBodyRect.size.x,
		"the text reclaims the speaker column (%s -> %s)" % [firstBodyRect.size.x, body.size.x])
	_check(body.get_parsed_text() == "It's just us.", "a short line replaces the previous one")

	dialog.free()

	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
