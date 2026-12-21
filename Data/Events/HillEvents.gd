extends Node


# Cassidy Hills Zone events. A claim-jumping crew works the hills
# above Twin Creek; the encounter choice resolves through the shared Cassidy
# Hills encounter pool. Unmapped outcomes stay explicit `none` choices.
var events = {
	"Claim Jumpers": {
		"text": "Three armed men are pulling a sluice apart at the creek ford, tossing another crew's tools down the bank. One of them spots you and rests a rifle on his shoulder, waiting to see what you do.",
		"image_type": "encounter",
		"choices": [
			{
				"label": "Draw on the claim jumpers",
				"result": "fight_claim_jumpers",
				"outcome": { "kind": "encounter", "poolZone": "cassidy_hills" }
			},
			{
				"label": "Ride around the claim",
				"result": "leave_claim_jumpers",
				"outcome": { "kind": "none" }
			}
		]
	},
	"Caved Shaft": {
		"text": "A timber frame has given way over an old shaft, and the hillside is still sliding into the hole. Fresh boot prints lead right up to the collapse and stop.",
		"image_type": "nature",
		"choices": [
			{ "label": "Dig for survivors", "result": "dig_shaft", "outcome": { "kind": "injury", "amount": 2 } },
			{ "label": "Look for another way down", "result": "search_shaft", "outcome": { "kind": "none" } },
			{ "label": "Mark it and keep moving", "result": "leave_shaft", "outcome": { "kind": "none" } }
		]
	}
}
