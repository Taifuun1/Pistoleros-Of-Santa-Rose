# Overview

Notes for actors types, both in the Overworld as well as in Shootouts.

`Data/Actors/Named People/<Name>.gd` is the single combat definition for every named character: the Party roster reads stats, class, Magazine, Moves and the starting weapon from it through `Globals/ActorDefinitions.gd`, so the roster and combat cannot drift. Party owns only membership (who has joined), the Rodeo for members whose actor file leaves it null, and the starting equipment instance.

The class list below is the design target; the authored actor files currently give Gwyneth and Aiyana `Gunslinger`, Manuel `Bottle Courage Bulldozer` and Morrison `Bobtail Guard`, which remains an open decision ([Issues](Issues.md)).

## Main party

Walker
Gunslinger

Gwyneth
Bobtail Guard

Manuel Cárdenas
Line Rider

Aiyana
Bottle Courage Bulldozer

Morrison Branson
Dust Whisperer


## NPC parties

Bandidos of El Sacramento
Mostly Gunslingers
Can be found almost anywhere on the map
Party composition depends on location, so many actor compositions are possible

Lead Diggers
Specializes in Dust Whisperers
Can be found mostly in the south-western section of the map

Running Deers
Specializes in Line Riders
Can be mostly found in the northern portions of the map

Freedom Riders
Specializes in Bottle Courage Bulldozers
Can be mostly found in the eastern portions of the map

Feds
Specializes in Bobtail Guards
Can be found almost anywhere on the map
Fairly similar, balanced party compositions
Danger level of Fed parties goes as, in ascending order, Deputy Patrols, County Officers, State Lawgivers, Texas Rangers, Feds


## Rodeos

Walker Langley
Walker is a special case, where his Rodeo changes based on the current main quest
Leaders duck
Every other turn, at the end of the turn, move one column backward
Regular Rodeo, only appears in the last main quest, the train robbery
Natural Gunslinger
Cannot Miss or Graze

Gwyneth Remington
Backpocket check
At the end of a fight, gain extra cash

Aiyana
Happy shot
Gain additional High Tailin' in the first column

Manuel Cárdenas
Camaradería
Main party members in front of Manuel gain additional MxHp or other buffs

Morrison Branson
Camp caretaker
At the end of the turn, cleanse one random affliction from adjacent characters

Gunslinger
- Six Shootin' up in shootouts
- Cleanse bleed on Shoot
- Damage type can't be decreased
- Gain additional cash after winning a shootout
- Increase Cylinder of position at the start of the Shootout for an amount of turns

Bobtail Guard
- Shoot marks enemy when hitting against Style
- Hit through taunt
- Cylinder can't be decreased
- Increase Cylinder for one turn after using an ability

Line Rider
- Cleanse poison on Shoot
- Flat damage pierce
- Shoot marks enemy when hitting against Sand
- Decrease damage type in an enemy column at the start of the fight

Bottle Courage Bulldozer
- Flat damage reduction when hit
- Damage reduction against first hit
- Immunity to Marks
- Position can't be disrupted
- Increase Cylinder of row or column at the end of every turn

Dust Whisperer
- Using all items refreshes items for free for the Shootout once
- Additional poison stacks on affliction
- Additional bleed turns on affliction
- Cleanse one random affliction from adjacent characters
- Gain resources after winning a shootout

## Abilities

Gunslinger
- Hit stride
    - Attack and self-increase Cylinder
- Sharp shot
    - Attack and bleed affliction
- Roll up sleeves
    - Self-increase damage type
- Cowboys whiskey
    - Self-cleanse bleed

Bobtail Guard
- Hunting bullet
    - Attack and poison affliction
- Hand shot
    - Cylinder drop affliction
- Shoot hat
    - Mark affliction

Line Rider
- Whiskey cure
    - Poison cleanse
- Reload more pellets
    - Self-increase damage piercing
- Corral herd
    - Disrupt first and second column positioning

Bottle Courage Bulldozer
- Cowboy up
    - Self-increase damage type defense
- Yell Yella
    - Self-taunt row or column
- Roll cylinder
    - Cylinder increase application
- Bulk shoulders
    - Disrupt second and third column positioning

Dust Whisperer
- Bleed cleanse and affliction
- Poison cleanse and affliction
- Damage type mark applications
- Damage decrease applications
- Damage piercing application

## Body Types

- Average
- Large
- Small
- Slender
- Slender and tall
- Wide

## Base Stats

- Six-shootin'
	- Weapon requirements
- High tailin'
	- Initiative
	- Combat actions
- Taffyin'
	- Shop haggling
	- Most NPC interactions
	- Combat actions
