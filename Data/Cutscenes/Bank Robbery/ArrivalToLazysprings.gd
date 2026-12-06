
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "Arrival to Lazysprings"
	},
	"nextLocation": {
		"sceneKey": "pregenerated_location",
		"location": "Lazysprings",
		"playerPosition": Vector2i(320, 320),
		"isTown": true
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(190, 240)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(240, 250)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(290, 240)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(340, 250)
		}
	],
	"shots": [
		{
			"object": "quest",
			"data": {
				"action": "start",
				"quest_id": "bank_robbery"
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Gwyneth Remington",
						"animation": "Walk"
					},
					{
						"actor": "Walker Langley",
						"animation": "Walk"
					},
					{
						"actor": "Aiyana",
						"animation": "Walk"
					},
					{
						"actor": "Manuel Cárdenas",
						"animation": "Walk"
					}
				]
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 1.2,
				"moves": [
					{
						"actor": "Gwyneth Remington",
						"position": Vector2i(250, 240)
					},
					{
						"actor": "Walker Langley",
						"position": Vector2i(300, 250)
					},
					{
						"actor": "Aiyana",
						"position": Vector2i(350, 240)
					},
					{
						"actor": "Manuel Cárdenas",
						"position": Vector2i(400, 250)
					}
				]
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Gwyneth Remington",
						"animation": "Walk"
					},
					{
						"actor": "Walker Langley",
						"animation": "Walk"
					},
					{
						"actor": "Aiyana",
						"animation": "Walk"
					},
					{
						"actor": "Manuel Cárdenas",
						"animation": "Walk"
					}
				]
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 1.2,
				"moves": [
					{
						"actor": "Gwyneth Remington",
						"position": Vector2i(250, 240)
					},
					{
						"actor": "Walker Langley",
						"position": Vector2i(300, 250)
					},
					{
						"actor": "Aiyana",
						"position": Vector2i(350, 240)
					},
					{
						"actor": "Manuel Cárdenas",
						"position": Vector2i(400, 250)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "There! That's Lazysprings!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Finally."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Let's go the saloon first thing we get there. My mouth is thirsty."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "Ayyy, I could use some good <i>compañía</i>, with drinks to quench my thirst."
			}
		},
		{
			"object": "quest",
			"data": {
				"action": "complete_objective",
				"quest_id": "bank_robbery",
				"objective_id": "arrive_in_lazysprings"
			}
		}
	]
}
