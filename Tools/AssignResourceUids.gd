extends SceneTree

## Assigns missing resource UIDs in .tscn/.tres header lines.
## Godot's Quick Open (Ctrl+P) and the editor UID cache only list resources that
## carry a `uid="uid://..."` entry; text resources written outside the editor do
## not get one automatically. This tool only edits the header line and never
## touches the rest of the file. Existing UIDs are left alone.
##
## Report only (prints every .tscn/.tres that has no UID):
##   godot --headless --script res://Tools/AssignResourceUids.gd
## Assign UIDs to every reported file:
##   godot --headless --script res://Tools/AssignResourceUids.gd -- --write
## Assign UIDs to specific files only:
##   godot --headless --script res://Tools/AssignResourceUids.gd -- --write res://Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn
##
## Afterwards let the editor re-index (focus the editor window, restart it, or
## run `godot --headless --editor --path . --quit-after 600`).

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var write := args.has("--write")
	var targets: Array = []
	for arg in args:
		if arg != "--write":
			targets.append(arg)
	if targets.is_empty():
		targets = _find_resources(".")
	var missing := 0
	for path in targets:
		if !(path.ends_with(".tscn") or path.ends_with(".tres")):
			continue
		var text := FileAccess.get_file_as_string(path)
		var first_line := text.get_slice("\n", 0)
		if !first_line.begins_with("[gd_scene") and !first_line.begins_with("[gd_resource"):
			continue
		if first_line.contains("uid=\"uid://"):
			continue
		missing += 1
		if write:
			var uid := ResourceUID.id_to_text(ResourceUID.create_id())
			var header := first_line.trim_suffix("]") + " uid=\"%s\"]" % uid
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(header + text.substr(first_line.length()))
			file.close()
			print("UID ", uid, " -> ", path)
		else:
			print("NO_UID ", path)
	print("MISSING=", missing, " write=", write)
	quit()


func _find_resources(directory: String) -> Array:
	var found: Array = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return found
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var path := directory.path_join(name)
		if dir.current_is_dir():
			found.append_array(_find_resources(path))
		elif name.ends_with(".tscn") or name.ends_with(".tres"):
			found.append(path)
		name = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found
