var data = {
	"type": "cutscene",
	"music": "Thematic/Adventure/Adventure1",
	"setting": {
		"quest": "Pistoleros Regroup",
		"location": "Great Fall Ridge"
	},
	"nextLocation": {
		"location": "Great Fall Ridge",
		"playerPosition": Vector2i(600, 125)
	},
	"initialCameraPosition": Vector2i(650, 125),
	"actors": [
		{
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(600, 125)
		},
		{
			#"name": "Gwyneth Remington",
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(700, 125)
		},
		{
			#"name": "Aiyana",
			"name": "Walker Langley",
			"type": "Named People",
			"position": Vector2i(700, 125)
		}
	],
	"shots": [
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "Where the hell could they be?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "We will never find them in the forest wandering aimlessly. Let's split up to cover more ground."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "What's that gonna help? It's like lookin' for a needle in a haystack."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "We will have a better chance... Bear!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "Huh?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "...Holy smokes. That was close."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "It's a real struggle. Now the Feds are hiring wildlife to find us. We'll never lose them."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "It was just a bear. We lost the feds in the chase."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "Hey, do you see that? There, in the river."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "What's that? A jacket?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "Damn it all! They fell down the waterfall with the cash!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "Could have been. I'm not gonna count anyone out until I see their body."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "They're gone! All the bags, <i>gone</i>! What am I gonna do now?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "Calm it down, Walker! The Pistoleros will not be done in by a little water."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "They are all fine. We will just have to find them."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "They're gone! All of it..."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "A-ha! Found you! I could hear the both of you from a mile away!"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "We'll, mostly Walker."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "Oh, thank god you're alive, Aiyana. My heart skipped a beat when I saw the jacket in the water."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "Do you have the money? Did we get anything out of this miserable fuckup?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "Great to see you too, Walker. I'm fine, thank you for asking."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "And no, I don't have the money. The Feds were on our tail, which made it a bit difficult to keep track of it."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "I rode through a spruce thicklet. The branches tangled on me, and before I knew it, I was on the ground."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "The horse rode off with the money."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Walker",
				"text": "What about Manuel? Or Morrison? Did they get any of the bags?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "I found Manuel deeper in the woods. He's hurt in the leg."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "Do you have any of the gear on you? Or was it all on the horse?"
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Aiyana",
				"text": "I'm afraid it was all on the horse. I only have the clothes on my back."
			}
		},
		{
			"object": "dialog",
			"data": {
				"actor": "Gwyneth",
				"text": "...It's okay. Let's just go see Manuel."
			}
		},
		{
			"object": "party",
			"data": {
				"action": "recruit",
				"member": "Aiyana"
			}
		},
		{
			"object": "quest",
			"data": {
				"action": "complete_objective",
				"quest_id": "pistoleros_regroup",
				"objective_id": "find_aiyana"
			}
		}
	]
}
