extends CanvasLayer

## Cutscene dialog. `speaker` is the authored presentation label (for example
## `????` before Wyatt Garrett introduces himself); it is display-only and never
## changes the actor used for staging or animation.
##
## The speaker name sits above the speaker icon slot in the box's left column, so
## the name and icon never take a text row. The column has a fixed width, so a
## longer name is clipped instead of resizing the dialogue column. The line is
## shown exactly as authored, which leaves splitting a long beat to the dialogue
## data.

func setDialog(text, speaker := "") -> void:
	var speakerName := str(speaker).strip_edges()
	var speakerColumn: VBoxContainer = $DialogBackground/MarginContainer/HBoxContainer/Speaker
	var speakerLabel: Label = speakerColumn.get_node("SpeakerLabel")
	speakerLabel.text = speakerName
	speakerColumn.visible = speakerName != ""
	var body: RichTextLabel = $DialogBackground/MarginContainer/HBoxContainer/TextInset/Text
	body.clear()
	body.append_text("%s" % text)
	show()
