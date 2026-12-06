# H. Sword/Shield AutoStory: Wedgehurst Station to the eighth badge

Goal: continue `swsh.autostory` from where `02.02-train-to-wedgehurst` ends (inside Wedgehurst
Station, back from the Crown Tundra) through the Dragon Badge in Hammerlocke. Shield, English,
console B, the save of [swsh-dlc-access.md](swsh-dlc-access.md).

This page is a plan from the walkthroughs, not from the console. Each checkpoint still starts as a
guessed plan and is revised from where it fails (`swsh-dlc-access.md`, "Driven by programs").
**Uncertain** marks what the sources do not settle.

## What the plan assumes

- **The team is the level 65 team caught by hand in the Max Lair** (guide, "When it stops"). It
  obeys with no badges: in Sword and Shield only outsider Pokémon (traded, event, transferred) can
  disobey; Pokémon the player caught never do
  ([Obedience](https://bulbapedia.bulbagarden.net/wiki/Obedience): "From Generation I to
  Generation VIII, except in Legends: Arceus, only outsider Pokémon ... can disobey the player").
  Badges also cap the level of wild Pokémon that can be caught (20 with none, up to 55 with seven);
  that never matters here, since the plan catches nothing.
- **Battles are "press A"**: the lead's first move, every turn. Gym levels run from 19-20 (Milo) to
  46-48 (Raihan) ([Serebii, Gyms](https://www.serebii.net/swordshield/gyms.shtml)). What can still
  stop a press-A battle is listed under [Battle risks](#battle-risks).
- **Skip Movies is On** (set by `01.01`). With it the whole opening ceremony is skipped
  ([Motostoke](https://bulbapedia.bulbagarden.net/wiki/Motostoke), "Role").
- **Checkpoints take 1.5 to 3 minutes** and end at a save in the overworld with free control
  ([#784](https://github.com/dayfine/GamePilot/issues/784)). The splits below are a first guess;
  ids are `MM.NN-name`, no letter suffixes (R22).
- **Cameras.** Towns, routes, mines and gyms use a fixed camera: `walk` with `steer` legs, or
  `walk_route` on a waypoint map where the path is long. Only the Wild Area has a free camera
  (`style: free_camera`, `turn_camera`, `align_camera`), as Slippery Slope did in `02.01`.

## Milestones

| | Milestone | Starts | Ends (saved) | Badge |
|---|---|---|---|---|
| 02 | Wild Area, Motostoke, opening ceremony, **Flying Taxi** | Wedgehurst Station | Route 3, after Hop | none |
| 03 | Turffield (Milo, Grass) | Route 3 | outside Turffield Stadium | 1 |
| 04 | Hulbury (Nessa, Water) | Turffield | Hulbury, after The Captain's Table | 2 |
| 05 | Motostoke (Kabu, Fire) | Hulbury | Motostoke's Wild Area gate | 3 |
| 06 | Stow-on-Side (Allister, Ghost) | Wild Area | Stow-on-Side, after the mural | 4 |
| 07 | Ballonlea (Opal, Fairy) | Stow-on-Side | Hammerlocke, east side | 5 |
| 08 | Circhester (Melony, Ice) | Hammerlocke | Circhester, after the Hero's Bath | 6 |
| 09 | Spikemuth (Piers, Dark) | Circhester | Route 9, outside Spikemuth | 7 |
| 10 | Hammerlocke (Raihan, Dragon) | Route 9 | outside Hammerlocke Stadium | 8 |

### 02. Wild Area to Motostoke, the opening ceremony, the Flying Taxi

Sources: walkthrough [part 3](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_3)
and [part 4](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_4),
[Motostoke](https://bulbapedia.bulbagarden.net/wiki/Motostoke),
[Wild Area](https://bulbapedia.bulbagarden.net/wiki/Wild_Area),
[Flying Taxi](https://bulbapedia.bulbagarden.net/wiki/Flying_Taxi).

- **Walks.** Train to the Wild Area Station (the board-train `game_action` and `station_menu` of
  `01.16`; the Wooloo still block the line to Motostoke). Then the first Wild Area crossing, on
  foot, free camera: north out of the Meetup Spot, east then north through Rolling Fields and East
  Lake Axewell, up the stairs of the big gate into Motostoke. From the station the camera starts
  facing north. Motostoke is fixed camera: the main road north, a lift to the upper tier, the
  stadium in the north-east corner, the Budew Drop Inn in the middle of the north side, the Route 3
  exit in the north-west.
- **Forced scenes.** Sonia at the first Pokémon Center (Rotomi) and again outside; Leon at the lift
  (a held item); the sign-up desk in the stadium, with the first sight of Bede and Rose and a
  **uniform number** to pick; two short League staff scenes pointing at the inn; Sonia at the
  inn's statue; the receptionist, who ends the day (and heals the team); next morning a staff
  member offers a warp to the stadium; the front desk, the (skipped) ceremony; and on the way out
  the League staff member who gives the Flying Taxi.
- **Battles.** Four Team Yell grunts in the inn lobby: two singles, then a Multi Battle beside Hop
  against the last two. Each starts by talking to a grunt and accepting. Then Hop, near the Route 3
  exit.
- **Flying Taxi (milestone item).** Used from the Town Map: it lands at the Pokémon Center of any
  town already visited and at visited Wild Area spots, and not from indoors or caves. It does not
  shorten the story's first visit to anywhere, since every next town is new. What it changes for
  every later checkpoint: a retry or a pre-gym heal can start with "taxi to the town's Pokémon
  Center", a known pose, in place of a walk back.
- **Risks.** The Wild Area crossing is several times longer than `02.01` and the area follows the
  console clock and a daily weather (fog, sandstorm, snow hide landmarks; a template cut by day
  may not match at night). Holding the stick sideways there also turns the camera, so legs go
  straight ahead between `turn_camera` holds, as in `02.01`. Wandering Pokémon give chase and
  berry trees and dens sit on the way; the first pass near some spots opens a "You found a note!"
  prompt in the middle of a walk. The gate's wall is the natural `align_camera` landmark. The
  uniform number screen is new (**uncertain**: whether accepting its default with A is enough).
- **Checkpoints.**
  - `02.03-train-to-wild-area`: Wedgehurst gate, train, out of the station to the Meetup Spot.
  - `02.04-rolling-fields`: the first half of the crossing; save in the open.
  - `02.05-motostoke-gate`: East Lake Axewell, the stairs, into Motostoke.
  - `02.06-motostoke-sonia`: Pokémon Center scene, back outside, north to the lift, Leon.
  - `02.07-gym-challenge-sign-up`: stadium desk, uniform number, out to the inn's door.
  - `02.08-budew-drop-inn`: statue scene, four grunts, the receptionist, the next morning.
  - `02.09-opening-ceremony`: warp to the stadium, the desk, out again with the Flying Taxi.
  - `02.10-hop-at-route-3`: west along the upper tier, Hop, save on Route 3.

### 03. Turffield (Milo)

Sources: walkthrough [part 5](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_5)
and [part 6](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_6),
[Turffield Stadium](https://bulbapedia.bulbagarden.net/wiki/Turffield_Stadium).

- **Walks.** Route 3 west (Sonia in the middle: lore, the Escape Rope, a heal), then north into
  Galar Mine; the mine follows the cart tracks north; Route 4 is a short path north into Turffield.
  All fixed camera. Route trainers can be passed in the grass or behind their backs, but a timed
  walk should expect to be seen: `walk_clearing_battles` with trainer battles.
- **Forced scenes and battles.** Bede, just before the mine's exit. Milo and a runaway Wooloo at
  Turffield's entrance. Sonia's Yamper leads left to Sonia and the geoglyph. Hop in front of the
  stadium.
- **Gym mission.** Herd 20 Wooloo through four sections; they roll away from the player. From the
  second section a Yamper scatters them until its Gym Trainer is beaten. Losing or leaving resets
  the mission; beaten trainers stay beaten.
- **Needs.** The gym frame, shared by every gym: talk at the desk, the uniform change, the mission,
  the corridor, the leader (see the summary). For the herding, try plain walks first: sweep each
  section from behind, wall to wall, beat the trainer on the way, and repeat until the fade to the
  next section. If that does not converge, a `game_action` that reads where the white Wooloo are
  and walks behind the hindmost.
- **Risks.** The mine is dim: `fade_black` and the dialog reader need fixtures from it. The herding
  has no fixed solution (**uncertain** whether timed sweeps are enough).
- **Checkpoints.** `03.01-route-3-sonia`, `03.02-route-3-to-mine`, `03.03-galar-mine-bede`,
  `03.04-route-4-to-turffield` (Milo's scene, the Pokémon Center), `03.05-turffield-geoglyph`
  (Sonia, Hop, into the stadium), `03.06-wooloo-herding`, `03.07-milo`.

### 04. Hulbury (Nessa)

Sources: walkthrough [part 6](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_6)
and [part 7](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_7),
[Hulbury Stadium](https://bulbapedia.bulbagarden.net/wiki/Hulbury_Stadium).

- **Walks.** Route 5 east over the long bridge to Hulbury; in town to the stadium, east to the
  lighthouse and back, then the restaurant beside the Pokémon Center. Fixed camera.
- **Forced scenes and battles.** Hop on Route 5. Two Team Yell grunts holding up a man on the
  bridge; beating them gives the **Rotom Bike** (**uncertain**: one Double Battle or two singles).
  Rose, Oleana and Bede at Hulbury's entrance. The Gym Trainer at the stadium door sends the player
  to the lighthouse to fetch Nessa. After the badge, Rose and Sonia at The Captain's Table.
- **Gym mission.** A maze blocked by falling water. Red, yellow and blue switches each toggle every
  pipe of their colour. It has a fixed solution: an order of switches, with Gym Trainers on the
  path.
- **Needs.** No new kind: `walk` legs and an A press at each switch, in the fixed order. The order
  comes from a walkthrough video and the first console runs, not from the two sources above.
- **Risks.** A wrong press leaves the maze in a state the plan does not know; the checkpoint
  should leave by the entrance (which resets the mission) and fail cleanly. The bike changes walk
  speed from here on: decide per leg whether to ride, and keep the two speeds apart in plans.
- **Checkpoints.** `04.01-route-5-hop`, `04.02-route-5-rotom-bike`, `04.03-hulbury-arrival` (Rose,
  the Pokémon Center, the stadium door), `04.04-lighthouse-nessa`, `04.05-water-switches`,
  `04.06-nessa`, `04.07-captains-table`.

### 05. Motostoke (Kabu)

Sources: walkthrough [part 7](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_7)
and [part 8](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_8),
[Galar Mine No. 2](https://bulbapedia.bulbagarden.net/wiki/Galar_Mine_No._2),
[Motostoke Stadium](https://bulbapedia.bulbagarden.net/wiki/Motostoke_Stadium).

- **Walks.** East out of Hulbury into Galar Mine No. 2, through it to Motostoke Outskirts (night),
  and west into Motostoke's upper tier. Fixed camera.
- **Forced scenes and battles.** Hop at the mine's mouth; Bede inside; at the far end a Multi
  Battle beside Hop against two Team Yell grunts, then Kabu. At the Budew Drop Inn, Marnie battles
  the player, then the night passes. After the badge, Milo, Nessa and Kabu see the player off, and
  at the Wild Area gate Bede challenges Hop (a scene, not a battle for the player).
- **Gym mission.** Earn 5 points in three patches of grass, each with one visible wild Pokémon and
  a Gym Trainer who fights beside the player as a rival. A knock-out by the player is 1 point, a
  catch 2; if the trainer's Pokémon lands the knock-out, 0. The wild Pokémon comes back as soon as
  another one has been met, so five knock-outs are enough and nothing has to be caught.
- **Needs.** The battle loop with an ally on the field and a target to pick (shared with Multi and
  Double Battles), and a loop over the patches until the mission's end scene. A score reader is
  optional: the end scene is the signal.
- **Risks.** The mine's Stunfisk look like item balls and start a battle when stepped on (cleared
  like any other). The Outskirts at night and the purple mine need dark fixtures. The taxi could
  fly from Hulbury to Motostoke, but Kabu is first met in the mine and the gym may stay closed
  without it (**uncertain**): the plan walks.
- **Checkpoints.** `05.01-mine-no-2-bede`, `05.02-mine-no-2-team-yell` (Kabu, the exit),
  `05.03-motostoke-outskirts`, `05.04-inn-marnie`, `05.05-kabu-mission`, `05.06-kabu`,
  `05.07-send-off` (down to the Wild Area gate, Bede and Hop).

### 06. Stow-on-Side (Allister)

Sources: walkthrough [part 9](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_9)
and [part 10](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_10),
[Wild Area](https://bulbapedia.bulbagarden.net/wiki/Wild_Area),
[Stow-on-Side Stadium](https://bulbapedia.bulbagarden.net/wiki/Stow-on-Side_Stadium).

- **Walks.** The second Wild Area crossing, free camera, on the bike: over the bridge north of
  North Lake Miloch, then Bridge Field, Stony Wilderness and Hammerlocke Hills to the dragon-head
  stairs of Hammerlocke. Entering from Motostoke the camera starts facing south. With the Fire
  Badge an NPC offers to warp the player to just south of the bridge; take it, it is a known pose
  (**uncertain** where he stands). Then Hammerlocke (stadium straight ahead, the vault in the far
  west), Route 6 with its ladders, Stow-on-Side.
- **Forced scenes and battles.** Bede at the stairs. Rose at the city entrance, then inside the
  stadium (the power plant). Leon on the way west. Raihan at the vault door, Sonia on its top
  floor, Raihan's League Card on the way out. On Route 6 two Team Yell grunts (two singles), Hop,
  then Opal. In Stow-on-Side Hop battles at the foot of the stadium stairs, and Opal follows.
  After the badge: Sonia outside, a crash, up the stairs left of the stadium to Bede (battle) at
  the mural, then Rose and the mural's fall.
- **Gym mission.** Three sloped courses in a spinning teacup. The cup slides down by itself;
  rotating the left stick steers it; walls only slow it; spring-loaded hands (Shield) throw it
  across. A Gym Trainer waits at the end of each course.
- **Needs.** A `game_action` for the cup: rotate the stick clockwise or anticlockwise for a time.
  Open loop may do, since nothing in a course punishes a bad line; closed loop would need the
  cup's position. Ladders: **uncertain** whether pushing into one is enough.
- **Risks.** The second crossing is the longest free-camera walk of the whole plan, in an area
  with stronger wanderers than the south and the same clock and weather. Allister's team is all Ghost: a lead
  whose first move is Normal or Fighting does nothing. If his Cursola has Perish Body, a contact
  move faints the lead three turns later, so the switch prompt has to be handled.
- **Checkpoints.** `06.01-wild-area-bridge`, `06.02-stony-wilderness`, `06.03-hammerlocke-stairs`
  (Bede, Rose), `06.04-hammerlocke-stadium-rose` (and Leon), `06.05-vault-sonia`,
  `06.06-route-6-team-yell` (Hop, Opal), `06.07-route-6-to-stow-on-side`, `06.08-stow-on-side-hop`,
  `06.09-teacups`, `06.10-allister`, `06.11-mural-bede`.

### 07. Ballonlea (Opal)

Sources: walkthrough [part 11](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_11),
[Ballonlea Stadium](https://bulbapedia.bulbagarden.net/wiki/Ballonlea_Stadium).

- **Walks.** East from the stadium into Glimwood Tangle: right at the first T-junction, follow the
  path round, then keep to the right-hand wall into Ballonlea. A dark forest with a fixed camera: a
  `walk_route` map. Ballonlea is small, the stadium at its north end over a bridge.
- **Forced scenes and battles.** Marnie in the stadium lobby (her League Card). After the badge
  Opal offers a ride to Hammerlocke: accept. There: Bede and Opal near the stadium; further east,
  Sonia and the explosion; Leon; Hop.
- **Gym mission.** Three trainer battles. At the end of each battle's first turn Opal asks a
  two-way question; a right answer raises stats, a wrong one lowers them. Opal asks more during her
  own battle. Nothing fails the mission.
- **Needs.** The battle loop has to see a choice box in the middle of a battle. The engine's
  `answer` kind covers the choice itself; the answers are listed on the stadium page. Pressing A
  on every question also gets through, at the cost of some stat drops.
- **Risks.** The forest is the darkest fixed-camera area: `fade_black`, `dialog` and the overworld
  check need fixtures there, and glowing mushrooms beside the path start Impidimp battles when
  pressed A next to. Dragon moves do nothing to Fairy types.
- **Checkpoints.** `07.01-glimwood-tangle-west`, `07.02-glimwood-tangle-east`,
  `07.03-ballonlea-arrival` (Pokémon Center, Marnie), `07.04-opal-audition`, `07.05-opal`,
  `07.06-ride-to-hammerlocke` (Bede, Sonia, Leon, Hop; save at the east gate).

### 08. Circhester (Melony)

Sources: walkthrough [part 12](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_12),
[Circhester Stadium](https://bulbapedia.bulbagarden.net/wiki/Circhester_Stadium).

- **Walks.** Route 7 east over the bridge, then north (Team Yell blocks the way east). Route 8 is a
  maze of ruins, stairs and ladders; the walkthrough gives a direct path, and Falinks patrol out of
  holes on it. Then Steamdrift Way, short and snowy, into Circhester; the stadium is at the back of
  town past the Hero's Bath. Fixed camera; Route 8 wants a `walk_route` map.
- **Forced scenes and battles.** Hop on the Route 7 bridge. Cabbie Bruce on Route 7 cannot be
  avoided; on Route 8 a Double Battle (Jordan and Alison) blocks the path before Steamdrift Way.
  Hop in the stadium lobby (the leader's League Card). After the badge: Sonia and Hop in the
  restaurant on the west side (Bob's Your Uncle), then the Hero's Bath scene and a Hop battle.
- **Gym mission.** Three mazes of hidden pitfalls, crossed with Trap Detectors: the controller
  rumbles near a pit, and a visual mark on the rods shows the same. A fall returns the player to
  the last solid platform. The third maze is in hail that hides most of the screen.
- **Needs.** First try fixed `walk` legs along a safe path from a walkthrough (**uncertain**: the
  sources do not say the pits are in the same places every time, though a fixed layout is
  expected). If not, a reader for the rods' mark and a probe-and-step `game_action`. Rumble does
  not reach the capture card.
- **Risks.** Precise short legs with no wall to square against, and hail over the readers in the
  third maze. A fall looks like a fade: the plan must tell it from the maze's exit.
- **Checkpoints.** `08.01-route-7-hop`, `08.02-route-7-north`, `08.03-route-8-ruins-south`,
  `08.04-route-8-ruins-north`, `08.05-steamdrift-way` (the Double Battle, Circhester's Pokémon
  Center), `08.06-pitfall-mazes` (split after the second maze if long), `08.07-melony`,
  `08.08-heros-bath-hop`.

### 09. Spikemuth (Piers)

Sources: walkthrough [part 13](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_13),
[Spikemuth](https://bulbapedia.bulbagarden.net/wiki/Spikemuth).

- **Walks.** Route 9 south from Circhester over a bridge to the Team Yell scene; then Circhester
  Bay, which is water and needs the upgraded bike, round the central island either way to the south
  shore; Outer Spikemuth up the slope to the closed shutter, then south and round the corner to
  Marnie. Spikemuth is one street running east. Fixed camera.
- **Forced scenes and battles.** One Team Yell grunt on Route 9; winning has the bike upgraded to
  cross water. Marnie at the side entrance. In Spikemuth, Marnie again east of the Pokémon Center
  (Piers's League Card), then a grunt has the player change into the uniform. After the badge a
  stranger sends the player out to Route 9, where Leon is.
- **Gym mission.** A gauntlet of Team Yell grunts along the street; a Mr. Mime's invisible walls
  stop the player until the grunt in front is beaten. Piers at the stage at the far end. No
  Dynamax here.
- **Needs.** Riding on water: a mount press and `walk` legs at the bike's speed, with their own
  timings. Nothing new in the town: `walk_clearing_battles` east, where a stall at an invisible
  wall means a grunt is still unbeaten.
- **Risks.** The bay is wide water with few walls to stop a leg against, and Grapploct lie in wait
  on set paths. The whole gauntlet plus Piers is one long stretch with no heal: the Pokémon Center
  at the entrance comes first. Malamar's Contrary and Scrafty's Intimidate matter little at level
  65.
- **Checkpoints.** `09.01-route-9-team-yell`, `09.02-circhester-bay`, `09.03-outer-spikemuth-marnie`,
  `09.04-spikemuth-gauntlet-west`, `09.05-spikemuth-gauntlet-east`, `09.06-piers`,
  `09.07-route-9-leon`.

### 10. Hammerlocke (Raihan)

Sources: walkthrough [part 14](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_14),
[Hammerlocke Stadium](https://bulbapedia.bulbagarden.net/wiki/Hammerlocke_Stadium),
[Hammerlocke](https://bulbapedia.bulbagarden.net/wiki/Hammerlocke).

- **Walks.** The Route 9 Tunnel (short, empty, open only now) back to the east half of Route 7,
  west over the bridge into Hammerlocke, to the front of the stadium. Fixed camera.
- **Forced scenes and battles.** Hop at the tunnel's exit. Hop, Sonia, Leon and then Professor
  Magnolia in front of the stadium. After the badge Hop arrives in the stadium, and Sonia and
  Magnolia wait outside. The station scene with Hop and Raihan and the train to Route 10 belong to
  the next plan.
- **Gym mission.** No puzzle. The attendant at the end of the stadium corridor starts it; it is
  played in the Hammerlocke Vault: three Double Battles against Gym Trainers who each set a weather
  (rain, sun, hail). Raihan's own battle, back in the stadium, is also a Double Battle, in a
  sandstorm.
- **Needs.** Double Battles: two commands a turn and a target for each. Pressing A is expected to
  pick the first move and the default target (**uncertain** which target that is). The second
  slot comes from the party, so the order of the team matters.
- **Risks.** Whether the attendant takes the player to the vault and back or the player walks
  there (**uncertain**). Weather animations and their end-of-turn messages lengthen each turn.
  Flygon has Levitate. Could the taxi replace the tunnel walk? Hop's scene at the tunnel's exit
  may be needed (**uncertain**): the plan walks.
- **Checkpoints.** `10.01-route-9-tunnel` (Hop), `10.02-route-7-to-hammerlocke` (the scene at the
  stadium), `10.03-vault-double-battles`, `10.04-raihan`, `10.05-eighth-badge` (Hop, Sonia and
  Magnolia; save outside the stadium).

## Battle risks

What can stop "press A" with a level 65 team, in every milestone:

- **The first move runs out of PP or cannot hit.** A gauntlet such as Spikemuth's or a route of
  trainers spends a 5 or 10 PP move quickly, and an immune foe (Ghost against Normal or Fighting,
  Fairy against Dragon, Levitate against Ground) turns every press into a wasted turn. Heal before
  each gym, and choose the lead and its first move by hand once, before `02.03`.
- **Prompts inside a battle.** A new move to learn (levels above 65 still teach some), an
  evolution, a fainted lead's switch, Opal's questions, the target of a Double or Multi Battle.
- **Gym leaders Dynamax.** Three longer turns; the player never needs to.
- **Money and items** are not needed; whiting out is unlikely, and would put the player at the
  last Pokémon Center, not where the checkpoint started.

## What is new to build

Ranked by how many of the nine milestones need it.

| # | What | Kind | Milestones |
|---|---|---|---|
| 1 | Battle loop for trainers: new-move, evolution and switch prompts; Multi and Double Battle targets; a Dynamaxed foe | extend `mash_until_overworld` / `walk_clearing_battles`, new prompt readers | all nine |
| 2 | Heal at a Pokémon Center (walk in, nurse, walk out) | new `game_action`, or a shared list of events | all nine |
| 3 | Walks past trainers' lines of sight on long fixed-camera routes, with waypoint maps where the path is a maze (Galar Mine, Route 6, Glimwood Tangle, Route 8) | `walk_route` maps; trainer battles inside `walk_clearing_battles` | all nine |
| 4 | The gym frame: desk, uniform change, mission start, corridor, leader, badge scene | shared `talk` / `scene` events | 03-10 |
| 5 | Flying Taxi: open the Town Map, pick a visited town, confirm | new `game_action`, Town Map reader | 03-10 (retries and heals) |
| 6 | Readers under dark or obscured screens: mines, night, Glimwood Tangle, hail | fixtures and tolerance work on `fade_black`, `dialog`, overworld | 03, 05, 07, 08 |
| 7 | Rotom Bike: mount, bike-speed legs, riding on water | new `game_action`; leg timings | from 04; required in 09 |
| 8 | Ladders | **uncertain**: maybe plain `walk` | 06, 08 |
| 9 | Long free-camera crossings that hold under weather and time of day | more `align_camera` landmarks; maybe a heading read from the minimap | 02, 06 |
| 10 | Battle beside an ally with points (Kabu's mission) | loop over patches, built on 1 | 05 |
| 11 | Wooloo herding | sweeps with `walk`, else a new `game_action` with a Wooloo reader | 03 |
| 12 | Teacup steering | new `game_action` (stick rotation) | 06 |
| 13 | Pitfall mazes | fixed `walk` legs, else a Trap Detector reader | 08 |
| 14 | Uniform number entry | **uncertain**: maybe A only | 02 |

The water switches (04), Opal's questions (07, with `answer`), the Spikemuth gauntlet (09) and the
vault battles (10, once 1 is done) need no kind of their own.

## Open questions

- Which Pokémon leads, and with which first move? One strong neutral move with high PP would
  remove most of the battle risks; Ghost (06) and Fairy (07) decide what "neutral" must cover.
- Should the Wild Area crossings run at a fixed time of day, or carry day and night templates?
- Is the taxi worth using as the start of every checkpoint's retry, or only for heals?
- This page has no issue yet; #17 covers only the story up to the DLC.
