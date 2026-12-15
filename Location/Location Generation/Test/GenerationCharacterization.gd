extends RefCounted

## Fixture helpers for the generated-Location characterization suites
## (Docs/System Design/Iterative/Generated Location Polish.md, Phase 0).

const FORMAT_VERSION := 1


## Stable digest of generated data. Values are canonicalized first so dictionary
## insertion order cannot change the digest.
static func digest(value) -> String:
	return canonical(value).sha256_text().substr(0, 32)


static func canonical(value) -> String:
	if value is Dictionary:
		var keys: Array = value.keys()
		keys.sort()
		var parts := PackedStringArray()
		for key in keys:
			parts.append("%s:%s" % [str(key), canonical(value[key])])
		return "{%s}" % ",".join(parts)
	if value is Array:
		var parts := PackedStringArray()
		for item in value:
			parts.append(canonical(item))
		return "[%s]" % ",".join(parts)
	if value is PackedStringArray:
		var parts := PackedStringArray()
		for item in value:
			parts.append(str(item))
		return "[%s]" % ",".join(parts)
	if value is bool:
		return "true" if value else "false"
	if value is int:
		return str(value)
	if value is float:
		# JSON round-trips turn integers into floats; print integral values the
		# same way so a fixture comparison is type-insensitive.
		if is_equal_approx(value, roundf(value)) and absf(value) < 1e15:
			return "%d" % int(roundf(value))
		return "%.6f" % value
	if value is Vector2i:
		return "%d,%d" % [value.x, value.y]
	return str(value)


## Row-major digest of a semantic tile grid restricted to the inclusive cell
## rectangle. Missing cells read as -1 so gaps are part of the fingerprint.
static func digestTiles(tiles: Dictionary, minimum: Vector2i, maximum: Vector2i) -> String:
	var parts := PackedStringArray()
	for y in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			parts.append("%d" % int(tiles.get(Vector2i(x, y), -1)))
	return digest(",".join(parts))


## @param path res:// path of the JSON fixture.
## @return the parsed fixture, or an empty Dictionary when it is absent or invalid.
static func readBaseline(path: String) -> Dictionary:
	if !FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


## @param data fixture contents written with sorted keys and two-space indent.
static func writeBaseline(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("GenerationCharacterization: could not write %s" % path)
		return false
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	return true
