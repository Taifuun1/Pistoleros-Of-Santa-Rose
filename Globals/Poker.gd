extends Node

enum SUITS {
	HEARTS,
	DIAMONDS,
	SPADES,
	CLUBS
}

const CARDS = [
	{
		"name": "Two of Hearts",
		"amount": 2,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Three of Hearts",
		"amount": 3,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Four of Hearts",
		"amount": 4,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Five of Hearts",
		"amount": 5,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Six of Hearts",
		"amount": 6,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Seven of Hearts",
		"amount": 7,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Eight of Hearts",
		"amount": 8,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Nine of Hearts",
		"amount": 9,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Ten of Hearts",
		"amount": 10,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Jack of Hearts",
		"amount": 11,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Queen of Hearts",
		"amount": 12,
		"suit": SUITS.HEARTS
	},
	{
		"name": "King of Hearts",
		"amount": 13,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Ace of Hearts",
		"amount": 14,
		"suit": SUITS.HEARTS
	},
	{
		"name": "Two of Diamonds",
		"amount": 2,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Three of Diamonds",
		"amount": 3,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Four of Diamonds",
		"amount": 4,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Five of Diamonds",
		"amount": 5,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Six of Diamonds",
		"amount": 6,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Seven of Diamonds",
		"amount": 7,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Eight of Diamonds",
		"amount": 8,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Nine of Diamonds",
		"amount": 9,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Ten of Diamonds",
		"amount": 10,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Jack of Diamonds",
		"amount": 11,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Queen of Diamonds",
		"amount": 12,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "King of Diamonds",
		"amount": 13,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Ace of Diamonds",
		"amount": 14,
		"suit": SUITS.DIAMONDS
	},
	{
		"name": "Two of Spades",
		"amount": 2,
		"suit": SUITS.SPADES
	},
	{
		"name": "Three of Spades",
		"amount": 3,
		"suit": SUITS.SPADES
	},
	{
		"name": "Four of Spades",
		"amount": 4,
		"suit": SUITS.SPADES
	},
	{
		"name": "Five of Spades",
		"amount": 5,
		"suit": SUITS.SPADES
	},
	{
		"name": "Six of Spades",
		"amount": 6,
		"suit": SUITS.SPADES
	},
	{
		"name": "Seven of Spades",
		"amount": 7,
		"suit": SUITS.SPADES
	},
	{
		"name": "Eight of Spades",
		"amount": 8,
		"suit": SUITS.SPADES
	},
	{
		"name": "Nine of Spades",
		"amount": 9,
		"suit": SUITS.SPADES
	},
	{
		"name": "Ten of Spades",
		"amount": 10,
		"suit": SUITS.SPADES
	},
	{
		"name": "Jack of Spades",
		"amount": 11,
		"suit": SUITS.SPADES
	},
	{
		"name": "Queen of Spades",
		"amount": 12,
		"suit": SUITS.SPADES
	},
	{
		"name": "King of Spades",
		"amount": 13,
		"suit": SUITS.SPADES
	},
	{
		"name": "Ace of Spades",
		"amount": 14,
		"suit": SUITS.SPADES
	},
	{
		"name": "Two of Clubs",
		"amount": 2,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Three of Clubs",
		"amount": 3,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Four of Clubs",
		"amount": 4,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Five of Clubs",
		"amount": 5,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Six of Clubs",
		"amount": 6,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Seven of Clubs",
		"amount": 7,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Eight of Clubs",
		"amount": 8,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Nine of Clubs",
		"amount": 9,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Ten of Clubs",
		"amount": 10,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Jack of Clubs",
		"amount": 11,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Queen of Clubs",
		"amount": 12,
		"suit": SUITS.CLUBS
	},
	{
		"name": "King of Clubs",
		"amount": 13,
		"suit": SUITS.CLUBS
	},
	{
		"name": "Ace of Clubs",
		"amount": 14,
		"suit": SUITS.CLUBS
	}
]

const HANDS = [
	"Royal Straight Flush",
	"Straight Flush",
	"Four of a kind",
	"Full house",
	"Flush",
	"Straight",
	"Three of a kind",
	"Two pairs",
	"Two of a kind",
	"High card"
]

enum BID_STATES {
	PASS,
	CALL
}

var PLAYER_PERSONALITIES = {
	"Casual": {
		"name": "Casual",
		"raiseLimit": 3
	},
	"Gambler": {
		"name": "Gambler",
		"raiseLimit": 5
	},
	"Pinchpenny": {
		"name": "Pinchpenny",
		"raiseLimit": 1
	},
	"Random": {
		"name": "Random",
		"raiseLimit": 10
	}
}

const PLAYER_CARD_PATHS = {
	"player1": {
		"card1": "Table/TableGrid/Player1/Player1Container/Player1CardsMarginContainer/Player1CardsContainer/CardSlot1",
		"card2": "Table/TableGrid/Player1/Player1Container/Player1CardsMarginContainer/Player1CardsContainer/CardSlot2"
	},
	"player2": {
		"card1": "Table/TableGrid/Player2/Player2Container/Player2CardsContainer/CardSlot1",
		"card2": "Table/TableGrid/Player2/Player2Container/Player2CardsContainer/CardSlot2"
	},
	"player3": {
		"card1": "Table/TableGrid/Player3/Player3Container/Player3CardsContainer/CardSlot1",
		"card2": "Table/TableGrid/Player3/Player3Container/Player3CardsContainer/CardSlot2"
	},
	"player4": {
		"card1": "Table/TableGrid/Player4/Player4Container/Player4CardsContainer/CardSlot1",
		"card2": "Table/TableGrid/Player4/Player4Container/Player4CardsContainer/CardSlot2"
	}
}

const TABLE_CARD_PATHS = {
	"card1": "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot1",
	"card2": "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot2",
	"card3": "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot3",
	"card4": "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot4",
	"card5": "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot5",
}

const DECK_PATH = "Table/TableGrid/DeckContainer/DeckPositionContainer/Deck"

## Save snapshot format for the settled Poker table state.
const STATE_FORMAT_VERSION := 2
const DEFAULT_PLAYER_MONEY := 100
const PLAYER_IDS := ["player1", "player2", "player3", "player4"]
const AI_PLAYER_IDS := ["player2", "player3", "player4"]
const PLAYER_ENTRY_KEYS := ["name", "money", "playerType", "personality"]
const ROTATION_KEYS := ["first_player", "small_blind", "big_blind"]
const DEFAULT_ROTATION := { "first_player": 0, "small_blind": 1, "big_blind": 2 }
const SMALL_BLIND := 2
const BIG_BLIND := 4
const BASE_MAX_HAND_BET := 25

var players = {
	"player1": {
		"name": "player1",
		"money": 100,
		"playerType": "player"
	},
	"player2": {
		"name": "player2",
		"money": 100,
		"playerType": "ai",
		"personality": PLAYER_PERSONALITIES.Casual
	},
	"player3": {
		"name": "player3",
		"money": 100,
		"playerType": "ai",
		"personality": PLAYER_PERSONALITIES.Gambler
	},
	"player4": {
		"name": "player4",
		"money": 100,
		"playerType": "ai",
		"personality": PLAYER_PERSONALITIES.Pinchpenny
	}
}


var rotation := DEFAULT_ROTATION.duplicate(true)
var ai_reset_pending := false
var table_town_id := ""
## Optional test/headless progression provider; production resolves Quests.
var progressionProvider: Node = null
var _boundLocations: Node = null


func _ready() -> void:
	_bindLocations(get_node_or_null("/root/Locations"))


func _exit_tree() -> void:
	_bindLocations(null)


func _bindLocations(provider: Node) -> void:
	if provider == _boundLocations:
		return
	if _boundLocations != null and is_instance_valid(_boundLocations) and _boundLocations.has_signal("townEntered"):
		var oldCallback := Callable(self, "_on_town_entered")
		if _boundLocations.is_connected("townEntered", oldCallback):
			_boundLocations.disconnect("townEntered", oldCallback)
	_boundLocations = provider
	if provider == null or !provider.has_signal("townEntered"):
		return
	var callback := Callable(self, "_on_town_entered")
	if !provider.is_connected("townEntered", callback):
		provider.connect("townEntered", callback)


func _on_town_entered(locationId: String) -> void:
	applyTownEntryReset(locationId)


## Resets swept AI bankrolls and rotation once on the authored Town entry.
## @param townId String entered Town id
## @return bool true when the reset ran
func applyTownEntryReset(townId: String) -> bool:
	if !ai_reset_pending:
		return false
	var normalized := townId.strip_edges()
	if !table_town_id.is_empty() and normalized != table_town_id:
		return false
	var canonical := _canonicalPlayers()
	for aiIdValue in AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		players[aiId] = canonical[aiId].duplicate(true)
	rotation = DEFAULT_ROTATION.duplicate(true)
	ai_reset_pending = false
	table_town_id = ""
	return true


## Versioned settled-table snapshot: AI roster/stacks, rotation and pending reset.
func exportState() -> Dictionary:
	var aiPlayers := {}
	for aiIdValue in AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		if players.has(aiId):
			aiPlayers[aiId] = players[aiId].duplicate(true)
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"players": aiPlayers,
		"rotation": rotation.duplicate(true),
		"ai_reset_pending": ai_reset_pending,
		"table_town_id": table_town_id,
	}


## Validates the whole snapshot before committing; a rejected payload leaves the
## live table roster and rotation untouched.
func importState(state) -> Dictionary:
	var expectedKeys := ["formatVersion", "players", "rotation", "ai_reset_pending", "table_town_id"]
	if !(state is Dictionary) or state.size() != expectedKeys.size():
		return { "success": false, "reason": "invalid_state" }
	for key in expectedKeys:
		if !state.has(key):
			return { "success": false, "reason": "invalid_state" }
	if typeof(state.get("formatVersion", null)) != TYPE_INT or int(state.formatVersion) != STATE_FORMAT_VERSION:
		return { "success": false, "reason": "invalid_state" }
	var playersValue = state.get("players", null)
	if !(playersValue is Dictionary):
		return { "success": false, "reason": "invalid_state" }
	var canonical := _canonicalPlayers()
	var validatedPlayers := {}
	for playerIdValue in playersValue:
		var playerId := str(playerIdValue)
		if !AI_PLAYER_IDS.has(playerId):
			return { "success": false, "reason": "invalid_state" }
		var validated = _validatedAiPlayer(playersValue[playerIdValue], playerId, canonical[playerId])
		if (validated as Dictionary).is_empty():
			return { "success": false, "reason": "invalid_state" }
		validatedPlayers[playerId] = validated
	for aiIdValue in AI_PLAYER_IDS:
		if !validatedPlayers.has(str(aiIdValue)):
			return { "success": false, "reason": "invalid_state" }
	var rotationValue = state.get("rotation", null)
	if !(rotationValue is Dictionary) or (rotationValue as Dictionary).size() != ROTATION_KEYS.size():
		return { "success": false, "reason": "invalid_state" }
	var validatedRotation := {}
	for keyValue in ROTATION_KEYS:
		var key := str(keyValue)
		if !(rotationValue as Dictionary).has(key):
			return { "success": false, "reason": "invalid_state" }
		var indexValue = (rotationValue as Dictionary)[key]
		if typeof(indexValue) != TYPE_INT or int(indexValue) < 0 or int(indexValue) >= PLAYER_IDS.size():
			return { "success": false, "reason": "invalid_state" }
		validatedRotation[key] = int(indexValue)
	if typeof(state.get("ai_reset_pending", null)) != TYPE_BOOL:
		return { "success": false, "reason": "invalid_state" }
	if typeof(state.get("table_town_id", null)) != TYPE_STRING:
		return { "success": false, "reason": "invalid_state" }
	var merged := _canonicalPlayers()
	for aiIdValue in AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		merged[aiId] = validatedPlayers[aiId]
	players = merged
	rotation = validatedRotation
	ai_reset_pending = bool(state.ai_reset_pending)
	table_town_id = str(state.table_town_id).strip_edges()
	return { "success": true, "reason": "" }


func _validatedAiPlayer(entryValue, playerId: String, expected: Dictionary) -> Dictionary:
	if !(entryValue is Dictionary):
		return {}
	var entry: Dictionary = entryValue
	for keyValue in entry:
		if !PLAYER_ENTRY_KEYS.has(str(keyValue)):
			return {}
	if typeof(entry.get("name", null)) != TYPE_STRING or str(entry.name) != playerId:
		return {}
	if typeof(entry.get("playerType", null)) != TYPE_STRING or str(entry.playerType) != str(expected.playerType):
		return {}
	if typeof(entry.get("money", null)) != TYPE_INT or int(entry.money) < 0:
		return {}
	var personaValue = entry.get("personality", null)
	if !(personaValue is Dictionary):
		return {}
	var persona: Dictionary = personaValue
	var expectedPersona: Dictionary = expected.personality
	if persona.size() != expectedPersona.size():
		return {}
	for personaKey in expectedPersona:
		if !persona.has(personaKey) or persona[personaKey] != expectedPersona[personaKey]:
			return {}
	return {
		"name": playerId,
		"money": int(entry.money),
		"playerType": "ai",
		"personality": expectedPersona.duplicate(true),
	}


## @param index int stored seat index in PLAYER_IDS
## @param activeIds Array active seat ids
## @return int resolved clockwise seat index, or -1 with no active seats
func resolveSeatIndex(index: int, activeIds: Array) -> int:
	if activeIds.is_empty():
		return -1
	var start := posmod(index, PLAYER_IDS.size())
	for offset in PLAYER_IDS.size():
		var candidate := (start + offset) % PLAYER_IDS.size()
		if activeIds.has(PLAYER_IDS[candidate]):
			return candidate
	return -1


func _nextActiveSeatIndex(index: int, activeIds: Array) -> int:
	if activeIds.is_empty():
		return index
	var start := posmod(index, PLAYER_IDS.size())
	for offset in range(1, PLAYER_IDS.size() + 1):
		var candidate := (start + offset) % PLAYER_IDS.size()
		if activeIds.has(PLAYER_IDS[candidate]):
			return candidate
	return start


## Resolves the stored rotation to concrete seat ids for one hand.
## @param activeIds Array active seat ids (money > 0)
## @return Dictionary { first_player, small_blind, big_blind, *_index }
func resolveHandRotation(activeIds: Array) -> Dictionary:
	var firstIndex := resolveSeatIndex(int(rotation.get("first_player", 0)), activeIds)
	var smallIndex := resolveSeatIndex(int(rotation.get("small_blind", 1)), activeIds)
	var bigIndex := resolveSeatIndex(int(rotation.get("big_blind", 2)), activeIds)
	if smallIndex >= 0 and bigIndex == smallIndex and activeIds.size() > 1:
		bigIndex = _nextActiveSeatIndex(smallIndex, activeIds)
	return {
		"first_player": PLAYER_IDS[firstIndex] if firstIndex >= 0 else "",
		"small_blind": PLAYER_IDS[smallIndex] if smallIndex >= 0 else "",
		"big_blind": PLAYER_IDS[bigIndex] if bigIndex >= 0 else "",
		"first_player_index": firstIndex,
		"small_blind_index": smallIndex,
		"big_blind_index": bigIndex,
	}


## @param activeIds Array active seat ids
## @param firstPlayerId String resolved first player id
## @return Array active ids clockwise starting at firstPlayerId
func orderedActiveIds(activeIds: Array, firstPlayerId: String) -> Array:
	var ordered := []
	var start := PLAYER_IDS.find(firstPlayerId)
	if start < 0:
		start = 0
	for offset in PLAYER_IDS.size():
		var id := str(PLAYER_IDS[(start + offset) % PLAYER_IDS.size()])
		if activeIds.has(id):
			ordered.append(id)
	return ordered


## Advances first-player and both blind seats clockwise, skipping inactive seats.
func advanceRotation(activeIds: Array) -> void:
	if activeIds.is_empty():
		return
	for keyValue in ROTATION_KEYS:
		var key := str(keyValue)
		var current := int(rotation.get(key, 0))
		rotation[key] = _nextActiveSeatIndex(current, activeIds)


## @return int authoritative main-quest progression level
func getProgressionLevel() -> int:
	var provider = progressionProvider
	if provider == null:
		provider = get_node_or_null("/root/Quests")
	if provider != null and provider.has_method("getProgression"):
		var progressionValue = provider.getProgression()
		if progressionValue is Dictionary:
			var levelValue := int((progressionValue as Dictionary).get("level", 1))
			if levelValue >= 1:
				return levelValue
	return 1


## @param playerMoney int wallet at hand start
## @return int maximum total contribution for one hand
func getHandCap(playerMoney: int) -> int:
	return mini(maxi(0, playerMoney), BASE_MAX_HAND_BET * getProgressionLevel())


## Persists the settled AI stacks and advances the rotation once.
## @param aiFunds Dictionary { aiPlayerId: money }
## @param activeIds Array seat ids with money > 0 after settlement
## @param townId String owning table Town id
func commitSettledHand(aiFunds: Dictionary, activeIds: Array, townId: String) -> void:
	for aiIdValue in AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		if players.has(aiId) and aiFunds.has(aiId):
			players[aiId].money = maxi(0, int(aiFunds[aiId]))
	advanceRotation(activeIds)
	var allAiZero := true
	for aiIdValue in AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		if int(players.get(aiId, {}).get("money", 0)) > 0:
			allAiZero = false
			break
	if allAiZero:
		ai_reset_pending = true
		table_town_id = townId.strip_edges()


## Canonical roster used by New Game and payload validation.
func _canonicalPlayers() -> Dictionary:
	return {
		"player1": { "name": "player1", "money": DEFAULT_PLAYER_MONEY, "playerType": "player" },
		"player2": { "name": "player2", "money": DEFAULT_PLAYER_MONEY, "playerType": "ai", "personality": PLAYER_PERSONALITIES.Casual.duplicate(true) },
		"player3": { "name": "player3", "money": DEFAULT_PLAYER_MONEY, "playerType": "ai", "personality": PLAYER_PERSONALITIES.Gambler.duplicate(true) },
		"player4": { "name": "player4", "money": DEFAULT_PLAYER_MONEY, "playerType": "ai", "personality": PLAYER_PERSONALITIES.Pinchpenny.duplicate(true) },
	}


## New Game: restore the canonical table roster, rotation and reset state.
func resetForNewGame() -> void:
	players = _canonicalPlayers()
	rotation = DEFAULT_ROTATION.duplicate(true)
	ai_reset_pending = false
	table_town_id = ""
