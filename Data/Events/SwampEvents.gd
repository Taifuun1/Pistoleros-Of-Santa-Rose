extends Node


var events = {
	"Quicksand": {
		"text": "One of your horses lurches sideways, leg sinking into the ground. What looked like solid earth is a patch of quicksand. The animal is panicking.",
		"image_type": "nature",
		"choices": [
			{ "label": "Work carefully to pull the horse free", "result": "free_horse_quicksand", "outcome": { "kind": "none" } },
			{ "label": "Cut the horse loose and move on", "result": "abandon_horse_quicksand", "outcome": { "kind": "none" } },
			{ "label": "Throw a rope and haul it out", "result": "rope_horse_quicksand", "outcome": { "kind": "none" } }
		]
	},
	"Alligator": {
		"text": "A pair of yellow eyes breaks the surface of the murky water ahead. Then another pair. The crossing you planned suddenly looks a lot more dangerous.",
		"image_type": "animal",
		"choices": [
			{ "label": "Find another crossing", "result": "find_crossing_gator", "outcome": { "kind": "none" } },
			{ "label": "Make noise to drive them off", "result": "scare_gators", "outcome": { "kind": "none" } },
			{ "label": "Cross fast and hope for the best", "result": "rush_crossing_gator", "outcome": { "kind": "injury", "amount": 3 } }
		]
	},
	"Fog Bank": {
		"text": "A thick wall of fog rolls in off the water, swallowing the trail ahead. Within minutes you can barely see your hand in front of your face.",
		"image_type": "weather",
		"choices": [
			{ "label": "Press on slowly and carefully", "result": "push_fog", "outcome": { "kind": "none" } },
			{ "label": "Make camp and wait for it to lift", "result": "wait_fog", "outcome": { "kind": "recover", "amount": 2 } },
			{ "label": "Try to navigate by sound", "result": "navigate_fog", "outcome": { "kind": "none" } }
		]
	},
	"Sunken Chest": {
		"text": "Something glints in the shallow water beside the trail — the corner of a wooden chest, half-submerged in the mud. It's padlocked.",
		"image_type": "item",
		"choices": [
			{ "label": "Haul it out and break the lock", "result": "open_chest", "outcome": { "kind": "loot", "money": 10, "items": [ { "kind": "resource", "definition_id": "emerald", "quantity": 1 } ] } },
			{ "label": "Look for a key nearby", "result": "search_key_chest", "outcome": { "kind": "none" } },
			{ "label": "Leave it — could be cursed", "result": "ignore_chest", "outcome": { "kind": "none" } }
		]
	},
	"Swamp Witch": {
		"text": "An old woman in ragged clothes stands knee-deep in the water, stirring something in a pot. She looks up at you with sharp, knowing eyes. 'I been expecting you.'",
		"image_type": "encounter",
		"choices": [
			{ "label": "Hear what she has to say", "result": "listen_witch", "outcome": { "kind": "none" } },
			{ "label": "Ask her about the area", "result": "question_witch", "outcome": { "kind": "none" } },
			{ "label": "Ride on — she gives you the creeps", "result": "ignore_witch", "outcome": { "kind": "none" } }
		]
	},
	"Mosquito Swarm": {
		"text": "A massive cloud of mosquitoes descends on your group. The horses are going wild and everyone is swatting frantically. You need to get out of here.",
		"image_type": "animal",
		"choices": [
			{ "label": "Ride hard to get clear", "result": "flee_mosquitoes", "outcome": { "kind": "none" } },
			{ "label": "Light a smoky fire to drive them off", "result": "smoke_mosquitoes", "outcome": { "kind": "none" } },
			{ "label": "Cover up and push through slowly", "result": "endure_mosquitoes", "outcome": { "kind": "injury", "amount": 2 } }
		]
	},
	"Marsh Roadblock": {
		"text": "A fallen cypress lies across the causeway ahead, and armed men are waiting in the reeds beside it. One of them taps a rifle against the trunk and tells you the road is closed unless you pay to pass.",
		"image_type": "encounter",
		"choices": [
			{ "label": "Draw on the marsh roadblock", "result": "fight_tillhill_roadblock", "outcome": { "kind": "encounter", "poolZone": "tillhill_marsh" } },
			{ "label": "Back away from the causeway", "result": "leave_tillhill_roadblock", "outcome": { "kind": "none" } }
		]
	}
}
