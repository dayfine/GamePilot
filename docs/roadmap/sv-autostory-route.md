# SV AutoStory checkpoint order

Read top to bottom for one save. The route finishes all three Paldea paths, The Way Home, both DLC stories, Perrin’s version-exclusive pair and, on an eligible save, Mochi Mayhem. Scarlet goes first for Raging Bolt. The same sequence applies to Violet with the substitutions below. Optional collections such as Snacksworth’s returning legendaries have their own programs. [Port roadmap](sv-autostory-port.md) · [Opening implementation PRs](sv-autostory-opening-prs.md)

**How to read the tables.** Each bold row label is a route objective. Within a Paldea row, each three-digit number names one checkpoint from the pinned PA source, in execution order. “New” identifies work introduced by GamePilot. Several PA checks repeat an anchor and have an empty action inside the save/retry wrapper. Keep that recovery boundary when porting it. The DLC and epilogue tables give proposed checkpoint ends. Confirm save/reload positions on console before marking them runnable. Across a sequence that locks saving, retain one pre-sequence save and verify the intermediate events on screen. [PA segment implementations](https://github.com/dayfine/Arduino-Source/tree/b9b477babc64274fb17aeab2ed6bf754e79ab4e5/SerialPrograms/Source/VideoGames/PokemonSV/Programs/AutoStory)

## M1–M4 · Tutorial and first clear on every track

| Objective | Checkpoints in play order |
|---|---|
| **M1.1 · Receive Fuecoco** | **New** Choose the configured language, character and name on the fresh profile. **000** Reach bedroom control. **001** Set and verify options. **002** Clear the map tutorial at the science NPC. **003** Receive Fuecoco, arrange moves and clear auto-heal. |
| **M1.2 · First battle and catch** | **004** Battle Nemona on the beach. **005** Receive Mom’s sandwich. **006** Catch and verify Lechonk during the catching tutorial. **007** Reach the cliff and trigger the mysterious cry. |
| **M1.3 · Reach Mesagoza** | **008** Rescue Koraidon/Miraidon and exit the cave. **009** Battle Arven and receive the legendary’s ball. **010** Talk to Nemona atop the lighthouse. **011** Reach Los Platos and unlock Let’s Go. **012** Reach Mesagoza South. |
| **M1.4 · Enter the academy** | **013** Battle Nemona at the gate. **014** Battle the Team Star grunts at the school entrance. **015** Meet Jacq in class. |
| **M1.5 · Start the Treasure Hunt** | **016** Meet Arven and follow the Cassiopeia dialogue. **017** Visit the staff room and receive the gym objective. **018** Meet Clavell and the professor. **019** Visit the dorm and pass time. **020** Leave for the Treasure Hunt and mount for the first time. Verify the three map objectives and save. |
| **M2.1 · Prepare a local team** | **New** Mount → Los Platos → catch the Lv 17 swamp Flamigo → catch Rookidee → heal and prepare the team’s moves and stats → register South Province (Area Three) Center. Check the party and drops before entering the Titan route. |
| **M2.2 · Stony Cliff Titan** | **041** Defeat both Klawf phases and verify dash. **042** Register Artazon West. This early visit supplies the fly point used again at M5.3. |
| **M3.1 · Reach Cortondo** | **New** Travel back from Artazon West to Mesagoza West Center. **021** Align at the West Gate fly point. **022** Reach South Province (Area Two) Center. **023** Reach Cortondo East. **024** Register for the gym test and reach Cortondo West. |
| **M3.2 · Bug Badge** | **025** Defeat the Olive Roll trainers and reset the olive’s starting position. **026** Complete the Olive Roll. **027** Return to Cortondo East. **028** Defeat Katy and reach Cortondo West. |
| **M4.1 · Open Sky Titan** | **029** Reach West Province (Area One) Central. **030** Defeat Bombirdier and verify swimming. **031** Reach West Province (Area One) North. **032** Recheck that anchor and the three barrage party slots. |
| **M4.2 · Dark Crew Badge** | **033** Clear the Segin Squad barrage, then defeat Giacomo and his Starmobile. **034** Reach Cascarrafa West. Verify the four clears so far on this save. |

## M5 · Finish Paldea

Keep the fork’s remaining order to reuse its existing approaches and puzzle scripts. Before each boss check the local party’s stats, HP, moves and stock. Use the roadmap’s local preparation loop if short. The route order below is proposed for that team and still needs the console passes.

| Objective | Checkpoints in play order |
|---|---|
| **M5.1 · Water Badge** | **035** Collect Kofu’s wallet at Cascarrafa. **036** Reach Porto Marinada. **037** Return the wallet and win the auction. **038** Defeat Kofu and return to Porto Marinada Center. |
| **M5.2 · Quaking Earth Titan** | **039** Defeat Great Tusk (Scarlet) or Iron Treads (Violet) and verify gliding. **040** Reach South Province (Area Three) Center. |
| **M5.3 · Grass Badge** | **New** Fly from the Area Three Center to the already registered Artazon West and reacquire the start of 043. Klawf and its reward are already complete. **043** Battle Nemona at the gym. **044** Complete the Sunflora search. **045** Defeat Brassius. **046** Reach East Province (Area One) Center. |
| **M5.4 · Fire Crew Badge** | **047** Recheck the Area One anchor. **048** Clear the Schedar Squad barrage and defeat Mela. **049** Reach East Province (Area Two) Center. |
| **M5.5 · Electric Badge** | **050** Reach Levincia South. **051** Register at the gym and clear the League dialogue. **052** Pass Iono’s hide-and-seek broadcasts and trainer fights. **053** Defeat Iono and reach Levincia North. |
| **M5.6 · Lurking Steel Titan** | **054** Recheck Levincia North. **055** Defeat both Orthworm phases and verify high jump. **056** Reach East Province (Area Three) Center. **057** Preserve the post-Titan save boundary. |
| **M5.7 · Poison Crew Badge** | **058** Recheck the Area Three start. **059** Clear the Navi Squad barrage and defeat Atticus. **060** Reach Medali Center. |
| **M5.8 · Normal Badge** | **061** Enter Medali Gym. **062** Order the secret menu dish, defeat Larry and clear the subsequent Nemona battle. **063** Reach Glaseado Mountain Center. |
| **M5.9 · False Dragon Titan** | **064** Recheck the mountain anchor. **065** Defeat Dondozo’s first phase. **066** Defeat the second Dondozo phase and Tatsugiri, then verify climbing. **067** Reach North Province (Area Three) Center. All five Titan powers are available. |
| **M5.10 · Fairy Crew Badge** | **068** Recheck the Area Three anchor. **069** Clear the Ruchbah Squad barrage and defeat Ortega. **070** Reach Montenevera Center. |
| **M5.11 · Ghost Badge** | **071** Register at Montenevera Gym. **072** Pass MC Sledge’s doubles test. **073** Defeat Ryme in doubles. **074** Reach Glaseado Gym Center. |
| **M5.12 · Ice Badge** | **075** Battle Nemona and register at Glaseado Gym. **076** Complete the slope run and defeat Grusha. **077** Reach North Province (Area One) Center. |
| **M5.13 · Fighting Crew Badge** | **078** Reach North Province (Area Two) Center. **079** Recheck that anchor. **080** Clear the Caph Squad barrage and defeat Eri. **081** Reach Alfornada Center. **082** Preserve the arrival save. All five bases are clear. |
| **M5.14 · Psychic Badge** | **083** Recheck Alfornada. **084** Pass Emotional Spectrum Practice, defeat Tulip, and return to the Center. Verify the full Paldea set of eight gym, five Titan and five Star badges. |
| **M5.15 · Pokémon League** | **085** Defeat Clavell and return to the academy fly point. **086** Reach the League entrance. **087** Pass Rika’s interview. **088** Defeat Rika → Poppy → Larry → Hassel. **089** Defeat Geeta and return to the League Center. |
| **M5.16 · Close the three paths** | **090** Defeat Nemona in Mesagoza for Victory Road. **091** Defeat Penny in the schoolyard and finish the Starfall Street dialogue. **092** Defeat Arven at Poco Path Lighthouse for Path of Legends and reach Los Platos. |
| **M5.17 · Area Zero stations** | **093** Enter Zero Gate and descend. **094** Clear Station 1’s encounter and lock. **095** Recheck Station 1. **096** Clear Station 2’s encounter and lock. **097** Recheck Station 2. **098** Clear Station 3’s encounter and lock. **099** Recheck Station 3. **100** Enter the crystal cavern. **101** Release Station 4’s lock. |
| **M5.18 · The Way Home** | **102** Open Zero Lab and clear the Paradox encounters. **103** Enter the lab and speak with the AI professor. **104** Defeat AI Sada/Turo and the Paradise Protection Protocol with the ride legendary, clear the form-change tutorial, then save and reload in the postgame. |

## M6 · The Teal Mask, the dex handoff and Bloodmoon

The baseline visits Kitakami after the Paldea credits and opens both DLC dexes before the single HOME handoff. The three mask recoveries can be done in any order. The proposed order starts at Wisteria Pond and ends on Oni Mountain for the return to the Dreaded Den. [Kitakami story walkthrough](https://pokejungle.net/pokemon-scarlet-violet-dlc/teal-mask-story-walkthrough/) · [Final Carmine battle and Bloodmoon sequence](https://www.pokeballinsider.com/pokemon-scarlet-violet-walkthrough/the-teal-mask/)

| Proposed checkpoint | End to verify |
|---|---|
| **M6.1 · School trip** | Meet Briar in the Paldea academy, obtain the Kitakami dex and travel to Mossui. Battle Carmine on arrival, stay at the community center and battle Kieran to begin orienteering. |
| **M6.2 · First two signboards** | Take the Loyalty Plaza photo, then the Kitakami Hall photo. Visit the Dreaded Den with Kieran and finish his battle before returning for the festival. |
| **M6.3 · Festival of Masks** | Meet the family, battle Carmine at the house, attend the festival, play Ogre Oustin’, follow Ogerpon and pick up the dropped Teal Mask. Return to Mossui. |
| **M6.4 · Last signboard** | Hear the grandfather’s account, visit the Paradise Barrens sign, battle Kieran and take the third photo. Verify the school assignment is complete. |
| **M6.5 · Repair the mask** | At Crystal Pool defeat Milotic with Carmine and obtain the Crystal Cluster. Return home, pursue Kieran to Loyalty Plaza, defeat him and witness the Loyal Three awaken. |
| **M6.6 · Defend Ogerpon** | Follow the trail via Kitakami Hall to the Dreaded Den, fight Munkidori, reunite Ogerpon with the Teal Mask and question the villagers in Mossui. Verify all three mask objectives appear. |
| **M6.7 · Wellspring Mask** | Defeat the enlarged Munkidori at Wisteria Pond with Carmine. Verify the first mask recovery. |
| **M6.8 · Cornerstone Mask** | Defeat the enlarged Okidogi in Paradise Barrens. Verify the second recovery. |
| **M6.9 · Hearthflame Mask** | Pursue Fezandipiti through Chilling Waterhead and defeat it. Verify all three masks, then bring Ogerpon back to Mossui. |
| **M6.10 · Catch Ogerpon** | Return to the Dreaded Den, defeat Kieran, clear Ogerpon’s four mask phases and take the scripted catch. Verify Ogerpon in the local party or boxes. |
| **M6.11 · Finish the school trip** | Put Ogerpon in the party, battle Carmine at Loyalty Plaza and return to the Mossui community center for the farewell. Verify the trip’s ending. |
| **M6.12 · Open the Blueberry dex** | Meet Director Cyrano at the Paldea academy, travel to Blueberry, battle Lacey and enter the Terarium. Confirm both regional dex listings are readable and save in free control at a known return point. |
| **M6.13 · HOME handoff and rewards** | Show Kitakami and Blueberry registered counts and, if needed, release the Switch for one loan batch. The player deposits compatible species in SV, opens and saves SV, returns the loans to HOME and reopens the story save. On explicit resume reread **Kitakami ≥150 and Blueberry ≥200**, claim available dex rewards and save. If already qualified, claim rewards directly. A short count resumes here. |
| **M6.14 · Perrin’s survey** | Return to Mossui and beat Perrin. Meet her in the Timeless Woods, defeat the wild Ariados, and submit ten distinct accepted species photos during the foggy-night survey. |
| **M6.15 · Catch Bloodmoon Ursaluna** | Defeat the Bloodmoon Beast, take the scripted catch and finish Perrin’s Mossui reward conversation. Verify the local catch and quest turn-in. |

## M7 · Catch the version’s two new Paradox Pokémon

| Proposed checkpoint | End to verify |
|---|---|
| **M7.1 · Obtain both photographs** | Return to Perrin at Savanna Rest Area 1. Verify both photos on screen after her 200-registration dialogue. Check the catching party and ball stock, then return to Zero Gate. |
| **M7.2 · First priority catch** | **Scarlet:** descend to the waterfall pool, identify and catch Raging Bolt. **Violet:** take the upper ledge above Research Station 1, identify and catch Iron Crown. Save before interaction, then save and reload to verify the local catch. |
| **M7.3 · Second catch** | **Scarlet:** reacquire the upper approach, reach the satellite dish and catch Gouging Fire. **Violet:** reach the fallen slab below Station 2 and catch Iron Boulder. Save and verify the second catch. Showing the pair to Perrin for the Sport Ball is an optional final check. |

The first route uses climb and glide. If a specific approach cannot be qualified with those abilities, persist which catch remains, execute M8 through permanent flight, and return to that catch from Zero Gate. The two-photo objective and any successful catch remain complete. Require catch evidence from this save even if the species was registered during the HOME handoff. [Perrin’s photographs and encounter locations](https://www.serebii.net/scarletviolet/paradoxperrin.shtml) · [Scarlet climb/glide demonstration](https://www.youtube.com/watch?v=fqyY2J3FlH0)

## M8 · The Indigo Disk

The four BB League challenges allow a free choice of order. Use **Lacey → Drayton → Amarys → Crispin** as a baseline: start at the coastal class, pick up the eligible trial pair on the way to Polar Plaza, and reuse the pair’s training in doubles. Check BP before each trial. Drayton covers his entry fee. [Runner’s trial route and local pair](https://note.com/mixer12/n/nceba309d34a6?hl=en) · [Indigo Disk story and Underdepths](https://www.pokeballinsider.com/pokemon-scarlet-violet-walkthrough/the-indigo-disk/)

| Proposed checkpoint | End to verify |
|---|---|
| **M8.1 · Qualify for the BB League** | Resume the coastal class, catch and show an Alolan form, and unlock BBQs. Meet and battle Carmine at Central Plaza, follow Drayton through the League Club introduction and its required throwing-style contribution, then the dorm and cafeteria, then register at reception. Verify the trials are available. Earn any missing trial BP through solo BBQs. |
| **M8.2 · Coastal Plaza** | Pass Lacey’s Pokémon quiz and defeat her Fairy doubles team. Verify her clear. |
| **M8.3 · Terarium team** | Catch the local Drilbur line and a compatible Levitate partner in Chargestone Cavern. Verify where each was caught, prepare moves and recovery items, and box ineligible party members before the trial. |
| **M8.4 · Polar Plaza** | Defeat all three of Drayton’s trial trainers using only the eligible Terarium team. Restore the story team once the trial is accepted and defeat Drayton in Dragon doubles. |
| **M8.5 · Canyon Plaza** | Fly through the rings in Amarys’s timed course and defeat her Steel doubles team. Verify the trial clear. The temporary trial flight has its own end. |
| **M8.6 · Savanna Plaza** | Collect and exchange Crispin’s trial ingredients, make a qualifying spicy sandwich and defeat his Fire doubles team. Verify all four BB Elite Four wins. |
| **M8.7 · BB League Champion** | Challenge Champion Kieran at the entrance and win the doubles battle. Verify the championship result and Briar’s summons. |
| **M8.8 · Enter the Underdepths** | Meet Briar in Classroom 1-4, assemble at the entrance and descend through Zero Lab using the Indigo Disk. Verify arrival beneath the original lab. |
| **M8.9 · Open the crystal barriers** | Defeat the required Stellar guardians in order: Glimmora → Noivern → Sandy Shocks (Scarlet) or Iron Thorns (Violet) → Garganacl. Confirm each corresponding barrier opens and reach the deepest chamber. |
| **M8.10 · Catch Terapagos** | Witness Kieran catch Terapagos, defeat him and Terapagos, then win the Stellar Terapagos battle and take the scripted catch. Verify local ownership, credits and free control. |
| **M8.11 · Unlock permanent flight** | Speak to Amarys in Classroom 3-2 and verify free flight outside the trial. Close any deferred M7 catch, then verify both native Paradox catches and Terapagos on the same save. |

## M9 · Optional epilogue, Mochi Mayhem

Run this continuation after both DLC stories on a save with access to the Mythical Pecha Berry. Use the eight-rematch order below as a repeatable circuit. A save that has already won the first Academy Ace Tournament enters at M9.3. [Academy Ace Tournament and first bracket](https://www.serebii.net/scarletviolet/academyacetournament.shtml) · [Mochi Mayhem walkthrough](https://www.serebii.net/scarletviolet/mochimayhem.shtml)

| Proposed checkpoint | End to verify |
|---|---|
| **M9.1 · Inspect the eight gyms** | Accept Geeta’s inspection assignment at the academy. Beat and record one rematch per gym in the original route’s order: Katy → Kofu → Brassius → Iono → Larry → Ryme → Grusha → Tulip. Report to Geeta and clear the dorm/rest dialogue. |
| **M9.2 · Win the first Academy Ace Tournament** | Enter the academy tournament, defeat Arven → Jacq → Dendra → Geeta and verify the first championship. |
| **M9.3 · Begin Mochi Mayhem** | Verify the Mythical Pecha Berry in the bag (from Mystery Gift). Interact with the peach decoration at Peachy’s in Mossui, take Arven’s call, meet friends at home in Cabo Poco, and travel together to Kitakami. |
| **M9.4 · Trace the mochi** | Meet Kieran, follow the community-center events and find the TV remote. With Kieran, defeat the two villagers in Mossui → his grandparents at Kitakami Hall → Arven and Penny back in Mossui. |
| **M9.5 · Catch Pecharunt** | At Loyalty Plaza defeat Nemona, then battle and catch Pecharunt. Verify the local catch, epilogue ending and a reloadable save. |
