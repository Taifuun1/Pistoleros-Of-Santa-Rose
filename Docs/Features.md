# Features

Forward-looking first-iteration backlog. Implemented systems and features with a dedicated design doc are indexed at the bottom instead of being duplicated here.

## Open features

### Overworld
- Locations and Towns have no proximity icon in the Overworld
    - As the player approaches a Location or Town, fade in an icon above its Overworld tile

### Supplies
- The party uses supplies while On the Trail
- Supplies must be bought before leaving for the Trail
- Supplies have two categories: party supplies and Shootout supplies
    - Party supplies are the long-term attrition of the party
        - Indicated by three bars, one per supply type
        - Used semi-randomly and automatically when triggered
        - Events, Shootouts and travel can trigger usage, including inside Locations
        - The player can camp manually
        - Camping can consume multiple supplies at once for extra benefits, such as cooking meals

### Tutorial
- Extend the playable Pistoleros Regroup prologue with a scripted Shootout teaching how Shootouts work, covering Moves, targeting, status effects and turn order
- Add first-time Town onboarding for shops, Trail departure, supplies and inventory management
- Add a camping tutorial once supplies and camping are implemented
- Ensure that the player can't skip tutorials in Town, before leaving for the first Trail

### NPC flavour system
- Populate Towns with background npcs
- This uses a pool of different generic npc sprites for each Town
- The NPCs move around, and "talk" to each other with speech bubbles
- NPCs can move into houses or out of them
- Persist individual NPCs until the player chooses to embark on a Trail or leave Town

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
