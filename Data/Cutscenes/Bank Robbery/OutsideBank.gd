
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "Outside the bank"
	},
	"nextLocation": {
		"sceneKey": "pregenerated_location",
		"location": "Snakeflats",
		"playerPosition": Vector2i(340, 300)
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(240, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(290, 250)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(340, 240)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(390, 250)
		},
		{
			"name": "Snakeflats Sheriff",
			"type": "Named People",
			"position": Vector2i(720, 240)
		},
		{
			"name": "Wyatt Garrett",
			"type": "Named People",
			"position": Vector2i(780, 240)
		},
		{
			"name": "Deputy",
			"type": "Named People",
			"position": Vector2i(840, 250)
		}
	],
	"shots": [
		{
			"object": "wait",
			"data": {
				"time": 0.6
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Where's Walker?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "We were in such a hurry, but he decides to drag his boots..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "Ey, we've got to go, <i>Amigo!</i> Hurry!"
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Snakeflats Sheriff",
						"animation": "Walk"
					},
					{
						"actor": "Wyatt Garrett",
						"animation": "Walk"
					}
				]
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 1.0,
				"moves": [
					{
						"actor": "Snakeflats Sheriff",
						"position": Vector2i(520, 240)
					},
					{
						"actor": "Wyatt Garrett",
						"position": Vector2i(580, 240)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "Well, well, what do we have here? I thought the commotion was just another saloon brawl, but looks like we've got some real bank robbers on our hands."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "You know, we don't appreciate any brigands 'round deeese parts, pardner."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "We ain't no brigands! We're the big <i>Amigos</i>, <i>amigo!</i>"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "...Hmmm...",
				"speaker": "????"
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Gwyneth Remington",
						"animation": "Shoot Revolver"
					}
				]
			}
		},
		{
			"object": "wait",
			"data": {
				"time": 0.4
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "You better stay back, lawgiver. We got a fist full of lead, and you're outgunned!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "Outgunned? Hah! Come in, boys!"
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Deputy",
						"animation": "Idle Rifle"
					}
				]
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 0.8,
				"moves": [
					{
						"actor": "Deputy",
						"position": Vector2i(660, 250)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Ahh... Shouldn't have said anything."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Too late for regrets! Start blasting!"
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Gwyneth Remington",
						"animation": "Shoot Revolver"
					},
					{
						"actor": "Aiyana",
						"animation": "Shoot Revolver"
					},
					{
						"actor": "Manuel Cárdenas",
						"animation": "Shoot Revolver"
					},
					{
						"actor": "Snakeflats Sheriff",
						"animation": "Shoot Revolver"
					},
					{
						"actor": "Wyatt Garrett",
						"animation": "Shoot Revolver"
					}
				]
			}
		},
		{
			"object": "wait",
			"data": {
				"time": 1.0
			}
		}
	]
}
