extends RefCounted
class_name MoveArt

const MOVE_ROOT := "res://Assets/Moves/"
const FALLBACK_PATH = "res://Assets/Icons/Moves.png"
const FALLBACK = preload("res://Assets/Icons/Moves.png")


static func pathForMove(moveName: String, moveData: Dictionary = {}) -> String:
	var authored := str(moveData.get("icon", ""))
	if !authored.is_empty() and ResourceLoader.exists(authored):
		return authored
	var convention := MOVE_ROOT + moveName.replace(" ", "") + ".png"
	if ResourceLoader.exists(convention):
		return convention
	return FALLBACK_PATH


static func textureForMove(moveName: String, moveData: Dictionary = {}) -> Texture2D:
	var path := pathForMove(moveName, moveData)
	if ResourceLoader.exists(path):
		return load(path)
	return FALLBACK
