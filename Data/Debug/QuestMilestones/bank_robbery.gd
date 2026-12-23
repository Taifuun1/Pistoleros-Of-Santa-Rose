extends Node

## Bank Robbery debug milestones (Docs/System Design/Iterative/Debug Quest State.md).
## Only Bank Robbery cutscenes are flagged: the save audit resolves every played
## name under the milestone's single arc.

var data = {
	"quest_id": "bank_robbery",
	"cutscene_arc": "Bank Robbery",
	"milestones": [
		{
			"id": "arrived",
			"label": "Arrived in Lazysprings — quest started",
			"completed_objectives": ["arrive_in_lazysprings"],
			"cutscenes": ["Arrival to Lazysprings"],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Town entry after the prologue; the saloon plan beat is available.",
		},
		{
			"id": "planned",
			"label": "Saloon plan done — fork open",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery"],
			"cutscenes": ["Arrival to Lazysprings", "Talk at Saloon"],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Clearwater Grove and ranch branches are both available.",
		},
		{
			"id": "funds_raised",
			"label": "Herb fund raised (200)",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds"],
			"cutscenes": ["Arrival to Lazysprings", "Talk at Saloon"],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Fund objective complete without a Trail history; the ranch branch is still open.",
		},
		{
			"id": "horses_won",
			"label": "Ranch won — horses secured",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "get_horses_from_texas_freedom"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Ranch branch complete; the herb fund is the remaining fork branch.",
		},
		{
			"id": "join_ready",
			"label": "Both branches done — join available",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(121, 43), "isTown": true },
			"notes": "Stand on the Lazysprings join trigger; Brewery After Money is available.",
		},
		{
			"id": "joined",
			"label": "Joined — Snakeflats plan agreed",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
				"Brewery After Money",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Depart the Trail again to travel to Snakeflats.",
		},
		{
			"id": "snakeflats",
			"label": "Travel done — at the Snakeflats bank",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
				"Brewery After Money", "Arrival at Snakeflats",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 25 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Snakeflats", "playerPosition": Vector2i(320, 330) },
			"notes": "Outside the bank; the In the Bank beat is available at the door.",
		},
		{
			"id": "bank_robbed",
			"label": "Bank robbed — 500 paid",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats", "rob_the_snakeflats_bank"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
				"Brewery After Money", "Arrival at Snakeflats",
				"In the Bank", "Outside Bank",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 525 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Snakeflats", "playerPosition": Vector2i(340, 300) },
			"notes": "Back on the street with the bank money; the Sheriff ambush is available.",
		},
		{
			"id": "escaped",
			"label": "Sheriff defeated — escaped Snakeflats",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats", "rob_the_snakeflats_bank", "escape_snakeflats"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
				"Brewery After Money", "Arrival at Snakeflats",
				"In the Bank", "Outside Bank", "After Fight", "W G Leaves With Gwyneth",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 525 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(294, 266), "isTown": true },
			"notes": "Back in Lazysprings at the saloon door; the return beat is available.",
		},
		{
			"id": "complete",
			"label": "Quest complete — returned to the saloon",
			"completed_objectives": ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats", "rob_the_snakeflats_bank", "escape_snakeflats", "return_to_lazysprings"],
			"cutscenes": [
				"Arrival to Lazysprings", "Talk at Saloon",
				"Texas Freedom Ranch", "Texas Freedom Fight End", "Texas Freedom Escape",
				"Brewery After Money", "Arrival at Snakeflats",
				"In the Bank", "Outside Bank", "After Fight", "W G Leaves With Gwyneth",
				"After Robbery Saloon",
			],
			"commands": [
				{ "type": "recruit", "members": ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"] },
				{ "type": "money", "amount": 525 },
				{ "type": "fund", "amount": 200 },
			],
			"scene": { "key": "pregenerated_location", "location": "Lazysprings", "playerPosition": Vector2i(320, 320), "isTown": true },
			"notes": "Completed Bank Robbery; use for post-quest or next-quest testing.",
		},
	],
}
