
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "Arrival at Snakeflats"
	},
	"nextLocation": {
		"sceneKey": "pregenerated_location",
		"location": "Snakeflats",
		"playerPosition": Vector2i(320, 330)
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(270, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(330, 250)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(390, 240)
		},
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(450, 250)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Put your masks on! Guns out! Get to the bank!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "YEEEHAAWWW!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "<i>Adelante!</i>"
			}
		},
		{
			"object": "quest",
			"data": {
				"action": "complete_objective",
				"quest_id": "bank_robbery",
				"objective_id": "travel_to_snakeflats"
			}
		}
	]
}
