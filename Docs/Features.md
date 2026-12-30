# Features

Forward-looking first-iteration backlog. Implemented systems and features with a dedicated design doc are indexed at the bottom instead of being duplicated here.

## Open features

### Overworld
- Locations and Towns have no proximity icon in the Overworld
    - As the player approaches a Location or Town, fade in an icon above its Overworld tile

### Supplies
- The party uses supplies while On the Trail
- Supplies must be bought before leaving for the Trail
- Supplies have two overlapping categories: party supplies and Shootout supplies
    - Party supplies are the long-term attrition of the party
        - Indicated by three numbers, one per supply type
        - The supplies are only counted when On Trail
        - Used semi-randomly and automatically when triggered
        - Events, entering new chunks int Locations and travel can trigger usage, including inside Locations
        - The player can camp manually
        - Camping can consume multiple supplies at once for extra benefits, such as cooking meals
    - Shootout supplies give benefits in Shootouts
        - Use a supply from the inventory to give a character or the party stat buffs
- Supply types
    - Prog
        - Represents the state of supplies
        - Food, supplies
        - Food is called Chuck
        - Affected by Overworld movement
            - Limits the amount that the player can move on the Overworld
        - Moving in the Overworld has a chance of draining prog
    - Fettle
        - Represents the morale of the party
        - Drinks, cigarets, girlies
        - Affected by explored chunks in generated Locations
            - Limits the amount of chunks that the player can explore
        - Entering a new chunk has a chance of draining fettle
    - Kilter
        - Represents the condition of the stagecoach
        - Kept up with parts and tools
        - Affected by events
            - Limits the amount of events that the player can go through
        - Resolving and event has a chance of draining kilter
            - Events can often cause damage themselves
- Supplies are bought from stores
    - General store sells all the supplies
    - Events can also give supplies
- Supply resources
    - Supply resources are items carried in the inventory
    - Some are passively used, some are activated from the inventory
    - Comestibles
        - Chuck
        - Used for Prog
    - Leisure
        - Drinks, cigarettes, and girlies
        - Used for Fettle
        - All Fettle resources can be used from the inventory for buffs on a party member or the whole party that last for one Shootout
        - Passive attrition use doesn't give buffs
    - Wagon parts
        - Parts and tools
        - Used for Kilter
- Resource definitions
    - Chuck
        - Chuck affects the MxHP, base stats and speed of the party
        - Chuck is a buff, never a debuff
        - The exception is MxHP
        - Used semi-randomly based on distance traveled in the Overworld
        - When there's no Chuck left, MxHP is drained instead
        - A "Camp" supply allows the party to camp
        - Max of 1-2 camps for each Trail
        - Camping opens a camping screen, that let's the player choose from comestibles in the inventory
        - Cook a meal based on the chosen comestibles
        - Each comestible has an effect on stats, which get added up to the meal total
        - Each stat should have a max it can be increased, based on the current party level
        - Buffs last for an amount traveled in the Overworld, or for an amount of Shootouts
        - Stack sizes should be relatively high, 4-10
        - Chuck buffs
            - Apple -> 1 MxHP
            - Bread -> 1 Six Shootin'
            - Beans -> 1 Taffyin'
            - Cabbage -> 1 High Tailin'
            - Carrot -> 1 Bleed resistance
            - Corn -> 10% Poison resistance
            - Ham -> 2 MxHP
            - Peach -> 2 Six Shootin'
            - SPAM -> 2 High Tailin'
            - Tomato -> 2 Taffyin'
            - Barley -> 1 Sand
            - Salt -> 1 Style
    - Drinks
        - Affects defensive stats, Sand and Style
        - Medium stack size, 3-4
        - Affects one party member
        - Drink buffs
            - Apple Jack
                - Expensive, High Sand increase
            - Cider
                - Cheap, low Style increase
            - Gin
                - Expensive, High Style increase
            - Sarsaparilla
                - Medium cost, increases both defensive stats
            - Whiskey
                - Cheap, low Sand increase
    - Cigarettes
        - Affects Cylinder
        - High stack size, 5-6
        - Affects one party member
        - Cigarette buffs
            - Church Goers
                - All Chambers are at least Graze
            - Gold Rush
                - Increase Chambers by +2 for each even Chamber
            - Good Samaritan
                - Increase Chambers by +2 for each uneven Chamber
            - Virginio
                - First Chamber gets +3, while second gets -3
            - Wild West
                - Random increases and decreases for all Chambers
    - Girlies
        - Affects weapon damage
        - Low stack size, 1-2
        - Affects the whole party
        - Girlie buffs
            - Bare Ankle
                - +2 to Rifle damage
            - Curvy Cowgirl
                - +2 to Revolver damage
            - Rough Rider
                - +2 to Shotgun damage
            - Saloon Madam
                - Expensive, +4 to all weapon types
    - Wagon parts and tools
        - Affects the speed and stats of the party
        - Wagon damage is a debuff, never a buff
        - Resolving an Event has a chance of draining parts
        - When out of parts, or an Event damages the Stagecoach directly, the party is affected
        - Tools are used to repair the Stagecoach if there's damage
        - Damage accumulates, and there's flat debuffs for each level of damage
        - Three damage levels
            - Road-worn
                - -2 to all base stats
                - -5% Overworld speed
                - -3 to both Style and Sand
            - Rattling
                - -4 to all base stats
                - -15% Overworld speed
                - -6 to both Style and Sand
            - Busted
                - -6 to all base stats
                - -25% Overworld speed
                - -9 to both Style and Sand
- Supply UI
    - Show the supply indicators in the top left
    - Show them in the Overworld and in Locations
        - Not in Shootouts, or when not On Trail
    - Organize the indicators from top to bottom, Prog, Fettle, and then Kilter
    - Show the icon, then the number to the right of it
    - Camping button below the indicators

### Tutorial
- Extend the playable Pistoleros Regroup prologue with a scripted Shootout teaching how Shootouts work, covering Moves, targeting, status effects and turn order
- Add first-time Town onboarding for shops, Trail departure, supplies and inventory management
- Add a camping tutorial once supplies and camping are implemented
- Ensure that the player can't skip tutorials in Town, before leaving for the first Trail
- Exlain the Trail in explicit detail in the tutorial
- A Journal tab where all the pages in tutorials can be viewed again
    - Add details like damage calculations also

### NPC flavour system
- Populate Towns with background npcs
- This uses a pool of different generic npc sprites for each Town
- The NPCs move around, and "talk" to each other with speech bubbles
- NPCs can move into houses or out of them
- Persist individual NPCs until the player chooses to embark on a Trail or leave Town

### Individual Cylinder patterns
- Generate random Cylinder patterns for weapons
    - Each Chamber has a range of possible values
- Add Cylinder patterns for characters and classes

### Miscellaneous
- Flair should pick from a few random choices when no flair is defined in the encounter data
    - Use the defined names in [Names.md](Names.md) file, defined in code as FLAIR_POOLS
    - If the flair is not defined as the specific flair text in the encounter data, then use the pool that the encounter data selects
- Events shouldn't show the outcome text, like "Nothing happened" redundantly, or a similar text multiple times
    - Hide it when there's no reward
    - Check if it needs to be hidden any other times
- Add subtle particle effects for herb interactables, remember to check the reveal shader interaction
- Remove "quality" from Clean Cut minigame
    - Get an amount of herbs based on total score
    - Scale the points so that the amount of herbs received increases more with higher score
        - 0-3 points per herb cut
        - 12 max points
        - Divide points like this:
            - 0-6 points = no herbs
            - 7-8 points = 1 herb
            - 9-10 points = 2 herbs
            - 11 points = 3 herbs
            - 12 points = 5 herbs
- Make the Trails functionality more clear
    - Hide the Trail indicator in town when the current quests gathering step is not active
    - Add a confirm prompt when leaving for the Trail
    - Make it so that the player has to enter a generated location before returning from the Trail
    - Add an "Abandon Trail" button somewhere in the Journal
        - Returns to town, loses all quest resources from inventory
        - Keep rest of inventory
- Create a generic map marker that is shared for all map markers
    - Needs to display an icon, and the Location name when hovered
- Change general stores to not sell healing items
    - General stores are only for supplies
    - Healing items are not sold, they are only found in interactables during quest locations
    - Weapon store sells thrown weapons
- Losing a Shootout should not throw the party back to town
    - Instead, an amount of resources are taken from the inventory
- Add Cylinder to character stats in the Journal

## Implemented or documented in detail

- Dynamic Overworld spawn parties: [Overworld Spawns](System%20Design/Overworld%20Spawns.md)
- Journal and its tabs: [Journal](System%20Design/Journal/Journal.md), [Overworld Map](System%20Design/Journal/Overworld%20Map.md), [Quests](System%20Design/Journal/Quests.md), [Character](System%20Design/Journal/Character.md), [Inventory and Equipment](System%20Design/Journal/Inventory%20and%20Equipment.md)
- Party formation, roster availability, Move selection and Character-tab presentation: [Party Implementation Plan](System%20Design/Iterative/Party%20Implementation%20Plan.md)
- Location vendors: [Location Vendors](System%20Design/Location%20Vendors.md), [Location Vendors Implementation](System%20Design/Iterative/Location%20Vendors%20Implementation.md)
- On the Trail and attrition gates: [System Coherence](System%20Design/System%20Coherence.md)
- Generated Location polish: [Generated Location Polish](System%20Design/Iterative/Generated%20Location%20Polish.md)
- Clean Cut minigame polish: [Clean Cut Polish Implementation Plan](System%20Design/Iterative/Clean%20Cut%20Polish%20Implementation%20Plan.md)
- Shared economy and Poker: [Shared Economy and Poker Implementation Plan](System%20Design/Iterative/Shared%20Economy%20and%20Poker%20Implementation%20Plan.md)
- Events, generated-Location events, journey modifiers and combat return: [Events Implementation Plan](System%20Design/Iterative/Events%20Implementation%20Plan.md)

## Next ordered work

See [Post-Issues next steps](System%20Design/Iterative/Next%20Steps%20Implementation%20Plan.md#post-issues-next-steps-current-plan) for the prioritized canonical quest rewards/progression, combat closure, shared economy/content and QA phases. Phase A scene ownership/failure hardening is complete; the open feature list above is not an instruction to bypass the remaining prerequisites. Deferred work collected from every doc is indexed in [Deferred Items](Deferred%20Items.md).
