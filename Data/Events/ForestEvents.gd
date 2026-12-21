extends Node


var events = {
	"Bear Encounter": {
		"text": "A large black bear blocks the trail ahead, standing on its hind legs and sniffing the air. It hasn't charged yet, but it's watching you intently.",
		"image_type": "animal",
		"choices": [
			{ "label": "Back away slowly", "result": "retreat_bear", "outcome": { "kind": "none" } },
			{ "label": "Make noise to scare it off", "result": "scare_bear", "outcome": { "kind": "none" } },
			{ "label": "Draw your weapon", "result": "draw_on_bear", "outcome": { "kind": "encounter", "poolZone": "kipley_wilds" } }
		]
	},
	"Hidden Trapper": {
		"text": "A grizzled old trapper steps out from behind a tree, rifle in hand but pointed at the ground. 'Easy now. Just checking who's passing through my territory.'",
		"image_type": "encounter",
		"choices": [
			{ "label": "Introduce yourself peacefully", "result": "greet_trapper", "outcome": { "kind": "none" } },
			{ "label": "Ask if he knows the area well", "result": "question_trapper", "outcome": { "kind": "none" } },
			{
				"label": "Keep moving and say nothing",
				"result": "ignore_trapper",
				"outcome": { "kind": "encounter", "poolZone": "kipley_wilds" }
			}
		]
	},
	"Fallen Tree": {
		"text": "A massive old pine has fallen across the trail, completely blocking the path. It's too big to jump and too long to easily go around in the dense undergrowth.",
		"image_type": "nature",
		"choices": [
			{ "label": "Chop through it", "result": "chop_tree", "outcome": { "kind": "none" } },
			{ "label": "Find a way around through the brush", "result": "detour_tree", "outcome": { "kind": "none" } },
			{ "label": "Backtrack to another route", "result": "backtrack_tree", "outcome": { "kind": "none" } }
		]
	},
	"Strange Sounds": {
		"text": "The forest goes quiet. Then — a low, rhythmic knocking sound echoes through the trees. Your horses' ears flatten. Something is out there, watching.",
		"image_type": "encounter",
		"choices": [
			{ "label": "Investigate the source", "result": "investigate_sounds", "outcome": { "kind": "none" } },
			{ "label": "Move quickly and quietly", "result": "sneak_past_sounds", "outcome": { "kind": "none" } },
			{ "label": "Make camp and wait for daylight", "result": "camp_sounds", "outcome": { "kind": "recover", "amount": 2 } }
		]
	},
	"Wild Berries": {
		"text": "A thicket of wild berry bushes lines the trail, heavy with ripe fruit. They look good, but you're not entirely sure what kind they are.",
		"image_type": "nature",
		"choices": [
			{ "label": "Pick and eat them — they look fine", "result": "eat_berries", "outcome": { "kind": "injury", "amount": 2 } },
			{ "label": "Identify them carefully first", "result": "identify_berries", "outcome": { "kind": "none" } },
			{ "label": "Leave them alone", "result": "ignore_berries", "outcome": { "kind": "none" } }
		]
	},
	"Abandoned Cabin": {
		"text": "A small log cabin sits in a clearing, door hanging open. Moss covers the roof and the windows are dark. It looks like no one has been here in years.",
		"image_type": "item",
		"choices": [
			{ "label": "Search inside", "result": "search_cabin", "outcome": { "kind": "loot", "money": 6, "items": [ { "kind": "item", "definition_id": "laudanum", "quantity": 1 } ] } },
			{ "label": "Make camp here for the night", "result": "camp_cabin", "outcome": { "kind": "recover", "amount": 3 } },
			{ "label": "Keep moving", "result": "ignore_cabin", "outcome": { "kind": "none" } }
		]
	}
}
