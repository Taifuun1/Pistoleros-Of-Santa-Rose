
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
- Extend the playable Pistoleros Regroup prologue with a scripted teaching Shootout covering Moves, targeting, status effects and turn order
- Add first-time Town onboarding for shops, Trail departure, supplies and inventory management
- Add a camping tutorial once supplies and camping are implemented

### Generated Location polish
- Larger chunk areas
- Fix apple pie pathfinding test not supposed to be there
- Placement bug where chunk is changed and the player is instantly thrown to the next chunk
- Clamp the camera to chunk borders
- Change leaving the Location to an interactable
- Add herb-picking minigames
- Add flavour and variety to chunks
    - Use bushes or empty tiles instead of only trees
    - Add more flowers
    - Record chunk vegetation in memory
- Make tight paths more visible, wider and generally more passable

## Implemented or documented in detail

- Dynamic Overworld spawn parties: [Overworld Spawns](System%20Design/Overworld%20Spawns.md)
- Journal and its tabs: [Journal](System%20Design/Journal/Journal.md), [Overworld Map](System%20Design/Journal/Overworld%20Map.md), [Quests](System%20Design/Journal/Quests.md), [Character](System%20Design/Journal/Character.md), [Inventory and Equipment](System%20Design/Journal/Inventory%20and%20Equipment.md)
- Location vendors: [Location Vendors](System%20Design/Location%20Vendors.md), [Location Vendors Implementation](System%20Design/Location%20Vendors%20Implementation.md)
- On the Trail and attrition gates: [First Steps Implementation Plan](System%20Design/First%20Steps%20Implementation%20Plan.md), [System Coherence](System%20Design/System%20Coherence.md)
- WFC generation architecture: [WFC Improvement Plan](System%20Design/WFC%20Improvement%20Plan.md), [WFC Review](System%20Design/WFC%20Review.md)

## Next ordered work

See [Post-Issues next steps](System%20Design/Next%20Steps%20Implementation%20Plan.md#post-issues-next-steps-current-plan) for the prioritized scene/failure cleanup, canonical quest rewards/progression, combat closure, shared economy/content and QA phases. The open feature list above is not an instruction to bypass those prerequisites.
