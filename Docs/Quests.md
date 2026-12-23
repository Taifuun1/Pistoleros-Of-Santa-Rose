# Canonical quests

This is the canonical quest sequence and story-reference for Pistoleros of Santa Rose. It is derived from the scene dialogue in `Docs/Dialogue/`; [Story](Story.md) remains the theme/cast/outline reference and supplies the final-scene outline for Train Robbery.

**Implementation status is deliberately separate from canon.** `pistoleros_regroup` is the complete playable tutorial. The five main quests have dialogue and cutscene data under `Data/Cutscenes/`; Bank Robbery also has its authored `bank_robbery` definition, B2 economy and B3 production content runtime, with the generated-Location foundation and production herb loop still open as B3.5a/B3.5b. The other four main quests have no quest definitions. The ids suggested below are stable implementation ids for future use, not a claim that those resources exist. Bank Robbery’s review/implementation plan is [Bank Robbery Implementation Plan](System%20Design/Iterative/Bank%20Robbery%20Implementation%20Plan.md).

## Sequence

| Story position | Quest | Suggested id | Dialogue and cutscene source | Current implementation |
|---|---|---|---|---|
| Prologue | **Pistoleros Regroup** | `pistoleros_regroup` | `Docs/Dialogue/Pistoleros Regroup.md`; `Data/Cutscenes/Pistoleros Regroup/` | Playable tutorial |
| Main quest 1 | **Bank Robbery** | `bank_robbery` | `Docs/Dialogue/Bank Robbery.md`; `Data/Cutscenes/Bank Robbery/` | B2 economy, B3 production content runtime, B3.5a generated-Location foundation and B3.5b/B5 production herb loop implemented and accepted |
| Main quest 2 | **Jailbreak** | `jailbreak` | `Docs/Dialogue/Jailbreak.md`; `Data/Cutscenes/Jailbreak/` | Dialogue/cutscene data only |
| Main quest 3 | **Stagecoach** | `stagecoach` | `Docs/Dialogue/Stagecoach.md`; `Data/Cutscenes/Stagecoach/` | Dialogue/cutscene data only |
| Main quest 4 | **Ghost Town** | `ghost_town` | `Docs/Dialogue/Ghost Town.md`; `Data/Cutscenes/Ghost Town/` | Dialogue/cutscene data only |
| Main quest 5, finale | **Train Robbery** | `train_robbery` | `Docs/Dialogue/Train Robbery.md`; `Data/Cutscenes/Train Robbery/`; final outline in `Docs/Story.md` | Dialogue/cutscene data only |

The prologue is followed directly by **Bank Robbery**. Its opening saloon scene in Lazysprings establishes the train-robbery goal and the first preparation steps. There is no canonical travel quest between the two.

The intended preparation for the Continental Train robbery is assembled across the whole sequence: money and basic equipment in Bank Robbery, special explosives in Jailbreak, oxen in Stagecoach, and Wells as explosives expert in Ghost Town. Morrison leaves the gang at the end of Ghost Town; Gwyneth returns during Jailbreak; Aiyana survives Jailbreak with a lasting limp.

## Prologue — Pistoleros Regroup

**Purpose:** introduce the gang after a failed robbery and reunite its five members.

- Walker wakes alone at **Finch Pond**, remembering gunfire and lost bags of cash, and goes looking for Gwyneth.
- At **Pine Meadows**, Gwyneth explains that the Feds scattered the gang and the money was lost.
- At **Great Fall Ridge**, a bear attack and equipment in the river suggest the others may have fallen down the waterfall. Aiyana emerges alive and says she found the injured Manuel.
- At **Blackberry Retreat**, the gang splints Manuel's leg. He explains that Morrison rode toward Littlehill Grove.
- At **Littlehill Grove**, Morrison is found with his horse, supplies and **one bag of cash**. The gang accepts the limited remaining score and decides to regroup in **Lazysprings**.

**Canonical outcome:** Walker, Gwyneth, Aiyana, Manuel and Morrison are reunited with a small amount of money and supplies. Bank Robbery begins with the gang's arrival in Lazysprings.

## Main quest 1 — Bank Robbery

**Purpose:** finance the first stage of the train-robbery plan and capture Gwyneth, forcing the Jailbreak arc.

- In the **Lazysprings saloon**, Walker proposes robbing the Continental Crossing Train. The gang identifies four needs: special civil-war-grade explosives, an explosives expert, safe-cracking equipment, and the money to acquire them.
- With too little money for a bank robbery, the gang accepts Morrison's suggestion to **pick herbs and sell them to local breweries**. Aiyana knows the southern forest herbs.
- The gang then needs horses. At **Texas Freedom's ranch**, Texas orders them off his land and a gunfight follows. The Pistoleros escape without settling the confrontation and obtain horses from another ranch.
- Once the equipment money is gathered, the brewery scene sends the gang to **Snakeflats** to rob its bank.
- The bank safe is blown open and the money loaded onto the horses. Outside, the **Snakeflats Sheriff** and his men confront the gang. Wyatt Garrett intervenes after the fight, reveals himself as **Deputy Marshal of the Midwest Law**, outdraws the gang and takes Gwyneth captive.
- Back in Lazysprings, the gang has the bank money but not Gwyneth. Aiyana and Manuel insist on rescuing her; Walker reluctantly agrees to a night jailbreak using special explosives. Morrison directs them to **West Field Mines near Copper Branch**.

**Canonical outcome:** the gang has robbery funds, horses and equipment, but Gwyneth is in Federal custody awaiting trial and likely hanging. The next objective is to acquire explosives and rescue her.

**Runtime status (2026-12-16):** the fork/join objective definition, separate 200-unit herb fund, saved Trail expedition and exactly-once Trail Return conversion, single 500-money `rob_the_snakeflats_bank` reward and multi-row Journal Next list are implemented. The production trigger contract, repaired 12-cutscene arc/stages, saloon/Snakeflats/bank Locations, the ranch cutscene-to-Shootout hand-off, encounters, Overworld anchors/map targets and Trail Return screen are also implemented. B3.5a is implemented. B3.5b's three Clearwater Grove expedition Locations, departure/Overworld code, persistent herbs and Clean Cut are accepted. B3.5c-1..6 fixed expedition Continue, required-border/arrival/source reachability with real player traversal, complete result/source validation before atomic harvest, stream-out/stream-in area reconciliation and same-id reseed replacement, held result acknowledgement and modal controls, and executed entrance/stable-return checks. The production Clearwater Grove expedition/B5 acceptance claim is restored; [Generated Location Polish](System%20Design/Iterative/Generated%20Location%20Polish.md) records the completed gates. The Lazysprings saloon building entrance is repaired, B4's particle-explosion pass is present, and horse art remains deferred; the confirmed Trail Return completes the authored fund objective. See [Bank Robbery Implementation Plan](System%20Design/Iterative/Bank%20Robbery%20Implementation%20Plan.md).

## Main quest 2 — Jailbreak

**Purpose:** rescue Gwyneth and obtain the rare explosives needed both for her jailbreak and for the later train robbery.

- At **Copper Branch**, Morrison explains that the bank money is insufficient for explosives for both jobs. The gang uses the local gold rush to make money by mining and taking valuables from prospectors.
- Once enough money is gathered at **West Field Mines**, **Carlos and the Bandidos of El Sacramento** ambush the gang and steal its money from the horses. The pursuit is paused while the gang learns the Bandidos' hideout location from the Copper Branch sheriff.
- The gang attacks the hideout, defeats Carlos and recovers the money. Carlos is left bleeding on the ground; the immediate canonical objective is recovering the gang's funds, not claiming his optional bounty.
- At **Sandy Cross**, Morrison reports that Gwyneth's hanging is scheduled for the next day. **Texas Freedom** returns, apologizes for the ranch confrontation and offers to help fight the Feds.
- The gang blows a hole in the jail at night and frees Gwyneth. In the courtyard, Wyatt Garrett and Federal reinforcements pin them down.
- Aiyana is shot in the leg during the escape attempt. Gwyneth pulls her to safety while Morrison blows up the jail office, creating enough confusion for the gang and Texas to escape. Wyatt withdraws and again promises another meeting.
- The rescued gang leaves Sandy Cross and heads north to **Fairpeaks**.

**Canonical outcome:** Gwyneth is free and the gang has the special explosives. Aiyana survives with a leg injury that becomes a lasting limp. Texas Freedom has changed from antagonist to ally, while Wyatt remains at large.

## Main quest 3 — Stagecoach

**Purpose:** acquire oxen strong enough to haul the Continental Train's valuables.

- At **Fairpeaks**, Aiyana receives treatment: she will live, but her mobility is permanently impaired. The gang still needs an explosives expert and a way to carry the expected gold.
- At the Messenger Post, **Evelyn Grace** explains that her caravan must cross the mountains through **Pilrose Pass**. The Pistoleros agree to escort the caravan to **Silverton** in exchange for its oxen. Aiyana remains in Fairpeaks because of her injury.
- The caravan meets Charokee defenders. Manuel uses whiskey and his hospitality to win an invitation to the native village, temporarily opening a peaceful path for the caravan.
- During the night celebration, Walker vomits and urinates on the village totem pole. The desecration is discovered in the morning, negotiations collapse, and the caravan fights its way through Pilrose Pass.
- In Silverton, Evelyn honors the bargain and leaves the oxen with the gang before continuing north.
- The Charokee are now hostile, so the gang cannot return through Pilrose Pass. It hunts bear around Silverton to finance winter clothing, fire-making equipment and maps for a western return route through the hills.
- The gang reaches **Lonmont Rise** and then **Pinewood Fields**. Wyatt Garrett has anticipated its route and ambushes it outside the saloon. Walker's covering fire lets the Pistoleros escape toward Fairpeaks.

**Canonical outcome:** the gang has the oxen and returns toward Fairpeaks, but its relationship with the Charokee is broken and Wyatt continues to track it. Only the explosives expert remains missing from the train-robbery preparations.

## Main quest 4 — Ghost Town

**Purpose:** recruit an explosives expert and resolve Morrison's disillusionment with Walker's leadership.

- Back in Fairpeaks, the gang searches northeast through **Oatman**, **Dusty Trail** and **Twin Creek** for an explosives expert. It learns of **Wells**, the last miner living in the abandoned Gold Springs.
- In the Twin Creek saloon, **Tennessee Hearts and Dallas Spades** cheat Aiyana at poker. Their duel turns into an attempted back-shot, stopped by Wells. The cheaters flee.
- Wells initially refuses to help. At Gold Springs he explains that he misses the town's former gatherings, and asks the gang to bring people back for a night of company.
- The poker cheaters retaliate by planting the Twin Creek saloon's stolen earnings in Wells's mine and accusing him of theft. A mob forms to lynch him.
- Morrison stops the violence by challenging the mob to spend a night in the allegedly haunted town and offering to fund a party. The gang raises the party money through work around **Tillhill Marsh**, avoiding Fed patrols by returning through Lazysprings.
- During the Gold Springs party, the cheaters attempt a fake ghost haunting. Manuel turns it into a dance, defusing the trick and giving the town a successful night.
- The next morning the townsfolk consider resettling Gold Springs. Walker's claim of another ghost scares them away again, although the figure is only a dog. Morrison, already frustrated by Walker's selfishness, leaves the gang and refuses to join the train robbery.
- Wells nevertheless agrees to become the gang's explosives expert and travels separately to Lazysprings.

**Canonical outcome:** Wells joins the train-robbery plan, but Morrison has left. The explosives, oxen and expert are ready; the gang's internal conflict is now as important as the Federal threat.

## Main quest 5 — Train Robbery

**Purpose:** execute the Continental Crossing Train robbery and conclude Walker's story.

- In Lazysprings, the gang plans to intercept the train near **Berry Ridge Farms**. Wells can follow the tracks, but his age and back pain prevent him from keeping pace with the train or climbing aboard.
- At the meeting point, rival gangs and Charokee attackers have already stopped the train and engaged the Feds. The Pistoleros use the chaos to board, intending to loot farther up the tracks while Wells follows.
- The train starts moving before the gang has control. The Pistoleros fight through Federal defenders toward the locomotive, eventually retreating onto the roof.
- The other gang members confront Walker over his selfishness and treatment of Morrison. Aiyana forces him at gunpoint to lead the push toward the valuables.
- On the roof, Walker finally faces Wyatt Garrett. Walker admits that he has no larger plan and that the others follow him mainly because of his shooting. In the ensuing fight he corners Wyatt, but Wyatt escapes onto a Fed-driven wagon.
- The dialogue ends with Walker turning to see **explosives on the train tracks**. [Story](Story.md) supplies the ending outline: the train is destroyed, the gang is dead and the valuables are lost. Mortally wounded, Walker reflects that he did not deserve his life but at least lived it. Vultures carry him into the sunset as the story ends.

**Canonical outcome:** the robbery ends in catastrophe rather than retirement. Wyatt survives; Walker and the gang die, and the score is unrecoverable.

## Using this document for implementation

- Treat the dialogue files and `Data/Cutscenes/<Arc>/` as scene content, not automatically executable quest objectives. Future quest definitions must explicitly choose which beats become objectives, Shootouts, travel gates, rewards and party changes.
- Preserve the five-main-quest ordering and their preparation dependencies. Do not make later preparation items available without the corresponding story state unless an alternate route is deliberately designed.
- The prologue is followed directly by Bank Robbery. Do not introduce a separate travel quest between them; Lazysprings is the opening Location of the first main quest.
- Wyatt Garrett's appearances are recurring story encounters; the implemented `WyattGarrettShowdown` boss data does not by itself complete any of these quests.
- `Docs/Dialogue/Other Scenes.md`, `Snippets.md` and `Steam Achievements.md` describe optional scenes, dialogue fragments and achievement ideas. They are not additional main quests and must not be inserted into the main-quest order.
- When an arc is implemented, add its quest resource and objective tests, then update the implementation column above. Do not mark a quest playable merely because its cutscene scripts exist.
