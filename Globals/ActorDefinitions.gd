extends RefCounted
class_name ActorDefinitions

## One loader for the authored actor definitions under Data/Actors, keyed by
## their data.actorName. Party membership and Shootout spawning both read this
## source, so a character cannot drift between the roster and combat.

const ACTOR_FOLDERS := [
	"res://Data/Actors/Named People",
	"res://Data/Actors/Bandits",
]

static var _cache := {}
static var _animationIds := {}


## Every authored actor keyed by actorName, scanned once per process.
static func all() -> Dictionary:
	if !_cache.is_empty():
		return _cache
	var definitions := {}
	for folder in ACTOR_FOLDERS:
		if !DirAccess.dir_exists_absolute(folder):
			continue
		for fileName in DirAccess.get_files_at(folder):
			if !fileName.ends_with(".gd"):
				continue
			var script = load("%s/%s" % [folder, fileName])
			if script == null:
				continue
			var holder = script.new()
			var entry = holder.get("data")
			if entry is Dictionary:
				var actorName := str((entry as Dictionary).get("actorName", ""))
				if actorName != "":
					definitions[actorName] = entry
					_animationIds[actorName] = fileName.get_basename()
			if holder is Node:
				holder.free()
	_cache = definitions
	return _cache


## Deep copy so callers cannot mutate the shared definition.
## @param actorName String data.actorName of the authored actor
static func byName(actorName: String) -> Dictionary:
	var entry = all().get(actorName, null)
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}


static func hasName(actorName: String) -> bool:
	return all().has(actorName)


## Registry id for the authored actor's source file (the animation registry uses
## file basenames for bandit variants whose spoken `actorName` differs).
static func animationId(actorName: String) -> String:
	all()
	return str(_animationIds.get(actorName, ""))


## Test seam: forget the scan so a fixture folder can be re-read.
static func clearCache() -> void:
	_cache = {}
	_animationIds = {}
