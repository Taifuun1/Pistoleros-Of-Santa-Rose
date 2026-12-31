extends RefCounted

## Explicit read/update policy for committed characterization fixtures.
## Normal test runs only read fixtures; writing requires --update-baseline.

const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")


static func updatesRequested() -> bool:
	return OS.get_cmdline_user_args().has("--update-baseline")


static func readRequired(path: String) -> Dictionary:
	if !FileAccess.file_exists(path):
		return { "success": false, "data": {}, "reason": "baseline is missing: %s" % path }
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return { "success": false, "data": {}, "reason": "baseline is unreadable: %s" % path }
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	var error := parser.parse(text)
	if error != OK:
		return { "success": false, "data": {}, "reason": "baseline JSON is malformed at line %d: %s (%s)" % [parser.get_error_line(), parser.get_error_message(), path] }
	var parsed = parser.data
	if !(parsed is Dictionary):
		return { "success": false, "data": {}, "reason": "baseline root must be a JSON object: %s" % path }
	return { "success": true, "data": parsed, "reason": "" }


static func writeRequested(path: String, data: Dictionary) -> Dictionary:
	if !updatesRequested():
		return { "success": false, "reason": "baseline updates require --update-baseline" }
	if !Characterization.writeBaseline(path, data):
		return { "success": false, "reason": "could not write baseline: %s" % path }
	return { "success": true, "reason": "" }
