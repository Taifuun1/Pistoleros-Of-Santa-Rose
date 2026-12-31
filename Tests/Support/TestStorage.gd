extends RefCounted

## Test-owned disk storage. Every save, slot, log, or generated artifact a suite
## needs lives below this helper's private root and can be deleted safely.

const ROOT_PARENT := "user://test-runs"


var root: String
var savePath: String
var slotDirectory: String

var _save_game: Node = null
var _previous_save_path := ""
var _previous_slot_directory := ""
var _previous_active_slot := ""
var _has_previous := false


func _init(testName: String) -> void:
	var safeName := ""
	for character in testName:
		var code := character.unicode_at(0)
		var allowed := (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or character == "_" or character == "-"
		safeName += character if allowed else "_"
	if safeName.is_empty():
		safeName = "test"
	root = ROOT_PARENT.path_join("%s-%d" % [safeName, OS.get_process_id()])
	savePath = root.path_join("savegame.json")
	slotDirectory = root.path_join("slots")


func configure(saveGame: Node) -> void:
	_save_game = saveGame
	if !_has_previous:
		_previous_save_path = str(saveGame.savePath)
		_previous_slot_directory = str(saveGame.slotDirectory)
		_previous_active_slot = str(saveGame.activeSlot)
		_has_previous = true
	DirAccess.make_dir_recursive_absolute(slotDirectory)
	saveGame.configure({}, {
		"savePath": savePath,
		"slotDirectory": slotDirectory,
		"activeSlot": "",
	})


func path(fileName: String) -> String:
	return root.path_join(fileName)


func isIsolated(saveGame: Node) -> bool:
	var prefix := root + "/"
	return str(saveGame.getActivePath()).begins_with(prefix) and str(saveGame.getSlotIndexPath()).begins_with(prefix)


func owns(path: String) -> bool:
	return path == root or path.begins_with(root + "/")


func removeOwned(path: String) -> bool:
	if !owns(path) or !isSafeRoot():
		return false
	_removeTree(path)
	return true


func cleanup() -> void:
	if !isSafeRoot():
		push_error("TestStorage refused to delete unsafe root '%s'" % root)
		return
	_removeTree(root)
	if _has_previous and _save_game != null and is_instance_valid(_save_game):
		_save_game.savePath = _previous_save_path
		_save_game.slotDirectory = _previous_slot_directory
		_save_game.activeSlot = _previous_active_slot


func isSafeRoot() -> bool:
	if !root.begins_with(ROOT_PARENT + "/"):
		return false
	var name := root.substr(ROOT_PARENT.length() + 1).trim_suffix("/")
	return !name.is_empty() and !name.contains("..")


func _removeTree(path: String) -> void:
	if !DirAccess.dir_exists_absolute(path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var fileName := directory.get_next()
	while fileName != "":
		var child := path.path_join(fileName)
		if directory.current_is_dir():
			_removeTree(child)
		elif FileAccess.file_exists(child):
			DirAccess.remove_absolute(child)
		fileName = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(path)
