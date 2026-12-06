
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "WG leaves with Gwyneth"
	},
	"nextLocation": {
		"overworld": true
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(700, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(310, 250)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(360, 240)
		},
		{
			"name": "Wyatt Garrett",
			"type": "Named People",
			"position": Vector2i(520, 240)
		},
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(580, 250)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "He got Gwyneth."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "Oooh, this isn't looking good..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Where the fuck is Walker? We we're out here getting blasted, and he's nowhere to be seen."
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": false,
				"animations": [
					{
						"actor": "Walker Langley",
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
						"actor": "Walker Langley",
						"position": Vector2i(360, 240)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "What took you so long?!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "I was gettin' the valuables from the office room."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Well, I'm glad you did that! We could really have used our best Gunslinger out here!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Nahhh, it seems you handled it just fine. Where's Gwyneth?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "He, <i>took</i>, Gwyneth!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "What?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "The Debuty Marshal of the Midwest Law just rolled up on us, and took Gwyneth!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Ain't no way some stuckup queezy flatboot wagon-driver came here just to look us down his nose."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "That's who he said he was, and he certainly wasn't some citydweller."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "He outgunned us all 4 to 1!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Well fuck..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "I thought you'd be able to handle things in a backwater like this."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "Unfortunate circumstances, it seems."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Walker, Gwyneth is <i><b>gone</b></i>!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker Langley",
				"text": "I know. Let's get back to Lazysprings saloon, then we'll talk what's next."
			}
		}
	]
}
