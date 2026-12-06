
var data = {
	"type": "cutscene",
	"setting": {
		"quest": "Bank Robbery",
		"location": "After the fight"
	},
	"initialCameraPosition": Vector2i(320, 220),
	"actors": [
		{
			"name": "Gwyneth Remington",
			"type": "Named People",
			"position": Vector2i(250, 240)
		},
		{
			"name": "Aiyana",
			"type": "Named People",
			"position": Vector2i(300, 250)
		},
		{
			"name": "Manuel Cárdenas",
			"type": "Named People",
			"position": Vector2i(350, 240)
		},
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(400, 250)
		},
		{
			"name": "Snakeflats Sheriff",
			"type": "Named People",
			"position": Vector2i(540, 250)
		},
		{
			"name": "Wyatt Garrett",
			"type": "Named People",
			"position": Vector2i(580, 240)
		}
	],
	"shots": [
		{
			"object": "wait",
			"data": {
				"time": 0.8
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Surrender! If you'll let us go, we'll spare your life!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "I'm not gonna give in to a bunch of criminals! You'll never take me alive!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "Hold on just a moment.",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "Huh? Don't tell me you're gonna negotiate!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "...Aren't you the Pistoleros of Santa Rose?",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "<i>gasp</i>"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "...I guess there's no point in hiding it. Yes, were the Pistoleros of Santa Rose!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "Hmph. No wonder you managed to outgun these yokels.",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Snakeflats Sheriff",
				"text": "Huh?!?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "That doesn't sound like regular lawgiver talk to me..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "I was here on my way to the East. I only stopped here for two reasons:",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "I needed a place to stay.",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "And I wanted to check on the smaller village and town law departments.",
				"speaker": "????"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Law departments? That sounds like Fed talk to me."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "And you wouldn't be far from the truth. I'm Wyatt Garrett, the Deputy Marshal of the Midwest Law."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "You're a highridin' fancy bootlickin' city vacator! Ain't no way the highest ranking Midwest lawgiver is in a tiny town like this one!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "Seems that fate works in mysterious ways."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "The Pistoleros of Santa Rose, in the flesh and alive."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "My journey has brought me to a gold mine. All I had to do was prospect, and I struck gold."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Enough of your cryptic yammerin'! Time to decide, let us go, or else!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "I am not letting the most wanted gang in all of the West of the hook."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Bad move, partner! You're outgunned 4 to 1! Better say your prayers!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "You're just <i>una gente de la ciudad!</i>"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "I am the The Law in the Midwest."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "And if it's my draw you're doubting..."
			}
		},
		{
			"object": "animation",
			"data": {
				"blocking": true,
				"animations": [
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
				"time": 0.4
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "...There."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth Remington",
				"text": "Holy smokes!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Manuel Cárdenas",
				"text": "This one doesn't feel so good..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Fuck!"
			}
		},
		{
			"object": "move",
			"data": {
				"blocking": true,
				"duration": 0.6,
				"moves": [
					{
						"actor": "Wyatt Garrett",
						"position": Vector2i(480, 240)
					},
					{
						"actor": "Gwyneth Remington",
						"position": Vector2i(500, 245)
					}
				]
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "Sadly, since I am quite alone, I don't have the means to take all of you in. Just one of you will have to do."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "No sudden moves now, or your friend bites the dust."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Let her go!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "If I'd have some Fed lawgivers here, I'd shoot you all dead. But alas, that will have to wait for another day."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "I will have to bid you farewell, as much as it pains me to do so."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Wyatt Garrett",
				"text": "But we will meet again. Mark my words."
			}
		}
	],
	"nextCutscene": {
		"arc": "Bank Robbery",
		"name": "W G Leaves With Gwyneth"
	}
}
