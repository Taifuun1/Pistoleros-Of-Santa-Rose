extends CanvasLayer

## Cutscene dialog. `speaker` is the authored presentation label (for example
## `????` before Wyatt Garrett introduces himself); it is display-only and never
## changes the actor used for staging or animation.

func setDialog(text, speaker := "") -> void:
	var speakerLabel: Label = $DialogBackground/MarginContainer/VBoxContainer/SpeakerLabel
	speakerLabel.text = str(speaker)
	speakerLabel.visible = !str(speaker).strip_edges().is_empty()
	$DialogBackground/MarginContainer/VBoxContainer/HBoxContainer/Text.clear()
	$DialogBackground/MarginContainer/VBoxContainer/HBoxContainer/Text.append_text("%s" % text)
	show()
