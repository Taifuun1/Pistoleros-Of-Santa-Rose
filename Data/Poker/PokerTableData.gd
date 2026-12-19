extends RefCounted
class_name PokerTableData

## Per-Town Poker table presentation data (Docs/System Design/Iterative/
## Shared Economy and Poker Implementation Plan.md §6–§7).

const DEFAULT_CARD_BACK: Texture2D = preload("res://Assets/Cards/CardBackRed.png")
const CARD_BACK_BY_TOWN := {
	"Lazysprings": preload("res://Assets/Cards/CardBackRed.png"),
	"Snakeflats": preload("res://Assets/Cards/CardBackBlue.png"),
}


## @param townId String authored Town id
## @return Texture2D the Town's card back, or the red fallback
static func cardBackForTown(townId: String) -> Texture2D:
	var normalized := townId.strip_edges()
	if normalized.is_empty():
		return DEFAULT_CARD_BACK
	var mapped = CARD_BACK_BY_TOWN.get(normalized, null)
	return mapped if mapped is Texture2D else DEFAULT_CARD_BACK