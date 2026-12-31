extends RefCounted
class_name ActorAnimationRegistry

## Data-driven animation states per actor id
## (Docs/System Design/Actor Animations.md). Each state slices consecutive
## frames from a sprite sheet (`wholeSheet` states use the sheet as a single
## full-size frame) and plays at `step` seconds per frame through the shared
## `Animations.gd` runtime. `defaultIdle`/`idleByWeapon` select the idle without
## per-actor hardcoded logic. States missing from the registry fall back to the
## actor's legacy scene through the service's merge, so unregistered actors keep
## working.

const DEFAULT_FRAME_SIZE := Vector2i(40, 40)
const DEFAULT_STEP := 0.15

var actors = {
	"WalkerLangley": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png", "frames": 8, "loop": false },
			# Uniform timing: Idle/Idle Revolver/Idle Rifle use 0.15s steps;
			# SpriteFrames-only states use 0.2s per frame.
			"Idle Look": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png", "frames": 8, "step": 0.2 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyRun.png", "frames": 8, "step": 0.2 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyWalk.png", "frames": 8, "step": 0.2 },
			"Ponder": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyPonder.png", "frames": 18, "step": 0.2 },
			"Push Hat": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyPushHat.png", "frames": 16, "step": 0.2 },
			"Tip": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyTip.png", "frames": 14, "step": 0.2 },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyThrow.png", "frames": 7, "step": 0.2 },
			# Authored per-frame timings, shared by actors whose draw sheets slice
			# the same frame counts. Shoot Revolver: 0.5s draw anticipation on
			# frame 0, 0.45s recoil hold on frame 7; the 0.05s tail flash folds
			# into the final frame (total 1.65s). Shoot Rifle: six 0.05s windup
			# keys, a 0.35s hold on frame 6, then frame 0 repeated for 0.25s as
			# return-to-ready via `sequence` (total 1.0s). Snap: 0.2s after the
			# snap and 0.3s reaction.
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Snap": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleySnap.png", "frames": 13, "frameTimes": [0.1, 0.1, 0.1, 0.1, 0.2, 0.1, 0.1, 0.1, 0.3, 0.1, 0.1, 0.1, 0.1] },
			"Draw Revolver Cool": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyDrawRevolverCool.png", "frames": 19, "step": 0.2 },
			"Draw Revolver Super Cool": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyDrawRevolverSuperCool.png", "frames": 30, "step": 0.2 },
		},
	},
	# Main party: the full authored template sets. "Shoot Revolver"/
	# "Shoot Rifle" feed the sequencer's weapon-to-state mapping; "Throw" and
	# "Walk" stay available for later consumers.
	"Aiyana": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationIdle.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationRun.png", "frames": 8 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationWalk.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Aiyana/AiyanaAnimationThrow.png", "frames": 7 },
		},
	},
	"GwynethRemington": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationIdle.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationRun.png", "frames": 8 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationWalk.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Gwyneth Remington/GwynethRemingtonAnimationThrow.png", "frames": 7 },
		},
	},
	"ManuelCárdenas": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationIdle.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationRun.png", "frames": 8 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationWalk.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Manuel Cárdenas/ManuelCárdenasAnimationThrow.png", "frames": 7 },
		},
	},
	"MorrisonBranson": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationIdle.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationRun.png", "frames": 8 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationWalk.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Morrison Branson/MorrisonBransonAnimationThrow.png", "frames": 7 },
		},
	},
	# Kipley Wilds bandits: rifle fighters carry the two
	# authored rifle states; the revolver-carrying Kipley Pistolero carries the
	# revolver pair. defaultIdle matches the carried weapon.
	"KipleyBobtailGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyDustWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyLineRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyWhiskeyBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyPistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	# Kipley Wilds veteran variations: data-only actor definitions that reuse
	# the five Kipley Wilds sheets above. Keys match the actor file / encounter
	# ids because runtime animation lookup uses the encounter actor name.
	"KipleyBobtailGuardTackDriver": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyDustWhispererSoftspoken": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyLineRiderDeadeye": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyWhiskeyBulldozerWeathered": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyPistoleroLeadSlinger": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"KipleyWildsPistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"KipleyWildsBobtailGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyWildsDustWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyWildsLineRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"KipleyWildsWhiskeyBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Cassidy Hills bandits: the same five bandit templates drawn
	# for Cassidy Hills, authored as data only. The rifle fighters carry the
	# rifle pair, the revolver-carrying Pistolero the revolver pair; draw
	# timings match every actor whose sheets slice the same frame counts.
	"CassidyPistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"CassidyGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyGuardTough": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyBulldozerGrizzled": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyBobtailGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyBobtailGuardTackDriver": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyBulldozerWeathered": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyLineRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyLineRiderDeadeye": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"CassidyPistoleroLeadSlinger": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"CassidyWhispererSoftSpoken": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Oakley Peak bandits: data-only Oakley Peak variants reusing the existing
	# Kipley Wilds sheets through the registry (no new art). The revolver
	# Pistolero carries the revolver pair; the four rifle fighters carry the
	# shared rifle pair and recovered draw timings.
	"OakleyPistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"OakleyGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"OakleyWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"OakleyRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"OakleyBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Urie Prairie bandits: data-only Urie Prairie variants reusing the existing
	# Cassidy Hills sheets through the registry (no new art). The revolver
	# Pistolero carries the revolver pair; the four rifle fighters carry the
	# shared rifle pair and recovered draw timings.
	"UriePistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/PistoleroAnimationCassidyHillsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"UrieGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/BobtailGuardAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"UrieWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/DustWhispererAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"UrieRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/LineRiderAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"UrieBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Cassidy Hills/WhiskeyBulldozerAnimationCassidyHillsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Tillhill Marsh bandits: data-only Tillhill Marsh variants reusing the existing
	# Kipley Wilds sheets through the registry (no new art). The revolver
	# Pistolero carries the revolver pair; the four rifle fighters carry the
	# shared rifle pair and recovered draw timings.
	"TillhillPistolero": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsIdleRevolver.png", "frames": 8 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/PistoleroAnimationKipleyWildsDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	"TillhillGuard": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"TillhillWhisperer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/DustWhispererAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"TillhillRider": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/LineRiderAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	"TillhillBulldozer": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/WhiskeyBulldozerAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Boss and supporting cast. Wyatt Garrett's authored set is
	# converted from his sheets with the same recovered draw timings; the
	# Deputy reuses the Kipley Wilds rifle guard sheets, so the first boss
	# fight needed no new art.
	"WyattGarrett": {
		"defaultIdle": "Idle",
		"idleByWeapon": { "revolver": "Idle Revolver", "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationIdle.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationIdleRevolver.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationIdleRifle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationRun.png", "frames": 8, "step": 0.2 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationWalk.png", "frames": 8, "step": 0.2 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
			"Throw": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationThrow.png", "frames": 7 },
			"Tip": { "sheet": "res://Assets/Characters/Named People/Wyatt Garrett/WyattGarrettAnimationTip.png", "frames": 14, "step": 0.2 },
		},
	},
	"Deputy": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsIdleRifle.png", "frames": 8 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Bandits/Kipley Wilds/BobtailGuardAnimationKipleyWildsDrawRifle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Texas Freedom: the ranch mini-boss. Authored rifle set; the rifle draw
	# sheet feeds both the fight's Shoot Rifle and the cutscene staging.
	"TexasFreedom": {
		"defaultIdle": "Idle Rifle",
		"idleByWeapon": { "rifle": "Idle Rifle" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomIdle.png", "frames": 8 },
			"Idle Rifle": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomIdleRIfle.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomRun.png", "frames": 8, "step": 0.2 },
			"Walk": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomWalk.png", "frames": 8, "step": 0.2 },
			"Push Hat": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomPushHat.png", "frames": 16, "step": 0.2 },
			"Tip": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomTip.png", "frames": 14, "step": 0.2 },
			"Shoot Rifle": { "sheet": "res://Assets/Characters/Named People/Texas Freedom/TexasFreedomDrawRIfle.png", "frames": 9, "sequence": [0, 1, 2, 3, 4, 5, 6, 7, 8, 0], "frameTimes": [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.35, 0.05, 0.05, 0.25] },
		},
	},
	# Snakeflats Sheriff: the bank-escape lawman. Authored revolver set.
	"SnakeflatsSheriff": {
		"defaultIdle": "Idle Revolver",
		"idleByWeapon": { "revolver": "Idle Revolver" },
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Unnamed People/Snakeflats Sheriff/SnakeFlatsSheriffIdleRevolver.png", "frames": 8 },
			"Idle Revolver": { "sheet": "res://Assets/Characters/Unnamed People/Snakeflats Sheriff/SnakeFlatsSheriffIdleRevolver.png", "frames": 8 },
			"Run": { "sheet": "res://Assets/Characters/Unnamed People/Snakeflats Sheriff/SnakeFlatsSheriffRun.png", "frames": 8, "step": 0.2 },
			"Walk": { "sheet": "res://Assets/Characters/Unnamed People/Snakeflats Sheriff/SnakeFlatsSheriffWalk.png", "frames": 8, "step": 0.2 },
			"Shoot Revolver": { "sheet": "res://Assets/Characters/Unnamed People/Snakeflats Sheriff/SnakeFlatsSheriffDrawRevolver.png", "frames": 11, "frameTimes": [0.5, 0.05, 0.15, 0.05, 0.05, 0.05, 0.05, 0.45, 0.05, 0.15, 0.1] },
		},
	},
	# Bank Assistant: the Snakeflats teller. Idle only; the hostage beat needs no
	# other state until the sheet grows (Bank Robbery plan, B4).
	"BankAssistant": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Unnamed People/Bank Assistant/BankAssistantIdle.png", "frames": 8 },
		},
	},
	# Location player: the embedded Idle/Run set of
	# PlayerLocationActor.tscn converted to data. It plays Walker Langley's
	# authored idle and run sheets as the player's location art.
	"PlayerLocation": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png", "frames": 8, "step": 0.1, "loop": true },
			"Run": { "sheet": "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyRun.png", "frames": 8, "step": 0.15, "loop": true },
		},
	},
	# Overworld wagon player: the directional Move set of
	# PlayerOverworldActor.tscn. The wagon's slow steps (0.5s/1.0s per frame)
	# are authored data; the per-view shadow coverage stays in the actor
	# script (shadow geometry itself unchanged).
	"PlayerOverworld": {
		"defaultIdle": "Move Down Side",
		"spriteOffset": Vector2(0, -24),
		"states": {
			"Move Down": { "sheet": "res://Assets/Map Entities/Wagon/WagonDown.png", "frameSize": Vector2i(24, 24), "frames": 2, "step": 1.0, "loop": true },
			"Move Down Side": { "sheet": "res://Assets/Map Entities/Wagon/WagonDownSide.png", "frameSize": Vector2i(24, 24), "frames": 4, "step": 0.5, "loop": true },
			"Move Side": { "sheet": "res://Assets/Map Entities/Wagon/WagonSide.png", "frameSize": Vector2i(24, 24), "frames": 4, "step": 0.5, "loop": true },
			"Move Up": { "sheet": "res://Assets/Map Entities/Wagon/WagonUp.png", "frameSize": Vector2i(24, 24), "frames": 2, "step": 1.0, "loop": true },
			"Move Up Side": { "sheet": "res://Assets/Map Entities/Wagon/WagonUpSide.png", "frameSize": Vector2i(24, 24), "frames": 4, "step": 0.5, "loop": true },
		},
	},
	# Vendor NPCs: the VendorActor scene plays the entry's default idle as the
	# shopkeeper's sprite, selected per room through its exported `animationId`.
	# Vendors without authored art leave `animationId` empty and keep the
	# scene's shared placeholder texture.
	"GeneralStoreShopkeeper": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/NPCs/Vendors/GeneralStoreShopkeeper.png", "frames": 8 },
		},
	},
	"GunstoreShopkeeper": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/NPCs/Vendors/GunstoreShopkeeper.png", "frames": 8 },
		},
	},
	"OutfitterShopkeeper": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/NPCs/Vendors/OutfitterShopkeeper.png", "frames": 8 },
		},
	},
	"BankShopkeeper": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/NPCs/Vendors/BankShopkeeper.png", "frames": 8 },
		},
	},
	"NewspaperShopkeeper": {
		"defaultIdle": "Idle",
		"spriteOffset": Vector2(0, -15),
		"states": {
			"Idle": { "sheet": "res://Assets/Characters/NPCs/Vendors/NewspaperShopkeeper.png", "frames": 8 },
		},
	},
	# Overworld wanderer: the first "runtime": "overworld" entry.
	# The service builds the OverworldAnimations runtime with per-state
	# Sprite2D nodes, so CanvasTexture normal maps survive the migration.
	"FluffyRabbit": {
		"runtime": "overworld",
		"defaultIdle": "Idle",
		"states": {
			"Idle": {
				"sheet": "res://Assets/Map Entities/Fluffy Rabbit/FluffyRabbit.png",
				"normalMap": "res://Assets/Map Entities/Fluffy Rabbit/FluffyRabbit_n.png",
				"frames": 4,
				"step": 0.2,
				"loop": true,
			},
		},
	},
}


func hasActor(actorId: String) -> bool:
	return actors.has(actorId)


func getActor(actorId: String) -> Dictionary:
	var entry = actors.get(actorId, null)
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}


func getStates(actorId: String) -> Dictionary:
	return getActor(actorId).get("states", {})


func defaultIdleFor(actorId: String, fallback := "Idle") -> String:
	return str(getActor(actorId).get("defaultIdle", fallback))


## Weapon-specific idle from `idleByWeapon`, or the actor's default idle.
func idleForWeapon(actorId: String, weaponId: String, fallback := "Idle") -> String:
	var entry := getActor(actorId)
	var idleByWeapon = entry.get("idleByWeapon", null)
	if idleByWeapon is Dictionary and (idleByWeapon as Dictionary).has(weaponId):
		return str((idleByWeapon as Dictionary).get(weaponId))
	return defaultIdleFor(actorId, fallback)
