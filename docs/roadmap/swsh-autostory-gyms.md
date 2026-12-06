# H. Sword/Shield AutoStory: Wild Area Station to the eighth badge

Goal: continue `swsh.autostory` from where `02.02-train-to-wild-area-station` ends (inside the
Wild Area Station, back from the Crown Tundra) through the Dragon Badge in Hammerlocke. Shield, English,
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
- **Neither Wild Area crossing is walked.** A blackout in the Wild Area ends with an offer of a
  warp to Motostoke's or Hammerlocke's entrance ([Shortcuts](#shortcuts)). The walks stay in the
  plan as the fallback.

## Shortcuts

What the game gives to avoid walking, and what the plan takes of it. Sources:
[Meetup Spot](https://bulbapedia.bulbagarden.net/wiki/Meetup_Spot),
[Wild Area](https://bulbapedia.bulbagarden.net/wiki/Wild_Area),
[Wedgehurst](https://bulbapedia.bulbagarden.net/wiki/Wedgehurst),
[Slippery Slope](https://bulbapedia.bulbagarden.net/wiki/Slippery_Slope),
[Black out](https://bulbapedia.bulbagarden.net/wiki/Black_out),
[Flying Taxi](https://bulbapedia.bulbagarden.net/wiki/Flying_Taxi), and the Any% speedrun notes
linked from [speedrun.com](https://www.speedrun.com/pkmnswordshield/guides/xcy6f)
([document](https://docs.google.com/document/d/132xsc5Ql84SnvQlN74FDoxs3B5EdVV-1L25m5wWWdqY), last
updated April 2020, so written for version 1.1).

- **Blackout warp in the Wild Area (taken, 03 and 07).** When the whole party faints in the Wild
  Area, the player wakes at the Meetup Spot, healed by the NPC there, wherever they last healed.
  She then offers an escort to the entrance of Motostoke (at any time) or of Hammerlocke (once the
  player has the Fire Badge), and warps the player to the foot of that city's stairs, facing south.
  Neither city has to have been visited: the speedrun reaches Motostoke for the first time this
  way (losing to the Onix left of the Meetup Spot), and Hammerlocke too ("Select Hammerlocke after
  dying"). This replaces both crossings.
  - *Cost.* Money: the highest level in the party times a base that grows with badges (8 with
    none, 36 with three, on Bulbapedia's table, which it marks as not confirmed for Sword and
    Shield). A party of one level 10 Pokémon loses a few hundred at most.
  - *How, with a level 65 team.* The team cannot lose to anything there. Through the Box Link, put
    one low-level Pokémon alone in the party (the save has the starter and the Slowpoke), lose to
    a wild Pokémon near the Meetup Spot, take the escort, then put the team back through the Box
    Link. Before the second use, the taxi flies to the Meetup Spot.
  - *On 1.3.2.* Bulbapedia's page describes it with the DLC stations in the same section, and
    gives no version limit; **uncertain** until seen on the console. Also **uncertain**: whether
    the NPC makes the same offer when simply talked to, with no blackout. If she does, the party
    swap and the lost battle are not needed: test that first.
  - *For automation.* A short free-camera walk to a wild Pokémon, a battle that is meant to be
    lost, one choice. More steps than a walk, but none depends on weather, light or a landmark.
- **Blackouts elsewhere (not taken).** Anywhere else the player goes back to the last Pokémon
  Center visited, which is behind, never ahead. Whiting out is a way back, and the taxi does that
  for free.
- **Flying Taxi (taken where it cuts a walk back).** It lands only where the player has been: every
  Pokémon Center of a visited town, the NPC camp of each route from Route 3 on, and four Wild Area
  spots: the Wild Area Station (Meetup Spot), outside Motostoke's entrance (East Lake Axewell),
  the Bridge Field nursery, and outside Hammerlocke's entrance (Hammerlocke Hills). It cannot be
  called indoors or in a cave. So it never replaces a first visit, but the speedrun uses it for
  every return, and the plan follows: to Motostoke's west Pokémon Center after the ceremony (03)
  and from just past Galar Mine No. 2, which skips most of Motostoke Outskirts (06); to Hammerlocke
  from the Route 9 Tunnel's exit, which skips the east half of Route 7 (11); and from a stadium's
  door to the town's Pokémon Center after each badge.
- **Flying Taxi in the DLC areas (not needed).** The Isle of Armor and the Crown Tundra have their
  own destinations, unlocked as each is visited (five on the Isle of Armor by the end of its
  story). This save has seen only Crown Tundra Station, Slippery Slope and the Max Lair. The Town
  Map scrolls between Galar and a visited DLC area; **uncertain** whether the taxi flies between
  them, and which Crown Tundra spots this save already has.
- **Trains (one taken).** Each station's menu lists the stations already opened by the story:
  Motostoke once the player has reached the front of the Budew Drop Inn, Hulbury after the Rose
  scene there, Hammerlocke after Hop's scene outside its station (the end of 08). None opens
  before the town is reached on foot. But Crown Tundra Station offers the Wild Area Station
  directly (seen on the console), and `02.02` takes it.
- **Offered warps (taken).** A League staff member outside the inn, to the stadium (03); Opal's
  ride from Ballonlea to Hammerlocke (08).
- **Nothing else found.** The speedrun notes use no glitch, no camp, den or bike trick and no
  menu trick to travel: only the two blackouts and the taxi. The Escape Rope goes back to a
  cave's entrance, not forward.

## Milestones

| | Milestone | Starts | Ends (saved) | Badge |
|---|---|---|---|---|
| 03 | Blackout warp to Motostoke, opening ceremony, **Flying Taxi** | Wild Area Station | Route 3, after Hop | none |
| 04 | Turffield (Milo, Grass) | Route 3 | outside Turffield Stadium | 1 |
| 05 | Hulbury (Nessa, Water) | Turffield | Hulbury, after The Captain's Table | 2 |
| 06 | Motostoke (Kabu, Fire) | Hulbury | Motostoke's Wild Area gate | 3 |
| 07 | Blackout warp to Hammerlocke, Stow-on-Side (Allister, Ghost) | Motostoke's Wild Area gate | Stow-on-Side, after the mural | 4 |
| 08 | Ballonlea (Opal, Fairy) | Stow-on-Side | Hammerlocke, east side | 5 |
| 09 | Circhester (Melony, Ice) | Hammerlocke | Circhester, after the Hero's Bath | 6 |
| 10 | Spikemuth (Piers, Dark) | Circhester | Route 9, outside Spikemuth | 7 |
| 11 | Hammerlocke (Raihan, Dragon) | Route 9 | outside Hammerlocke Stadium | 8 |

### 03. To Motostoke by blackout, the opening ceremony, the Flying Taxi

Sources: walkthrough [part 3](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_3)
and [part 4](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_4),
[Motostoke](https://bulbapedia.bulbagarden.net/wiki/Motostoke),
[Wild Area](https://bulbapedia.bulbagarden.net/wiki/Wild_Area),
[Flying Taxi](https://bulbapedia.bulbagarden.net/wiki/Flying_Taxi).

- **Walks.** `02.02` ends inside the Wild Area Station. At the Meetup Spot, the blackout warp
  ([Shortcuts](#shortcuts)): leave only the two weak story Pokémon in the party, walk out of the
  Meetup Spot to a wild Pokémon (a short free-camera leg; from the station the camera starts
  facing north), lose, accept the escort
  to Motostoke, put the team back. The player then stands at the foot of the gate's stairs facing
  south: turn and climb. Motostoke is fixed camera: the main road north, a lift to the upper
  tier, the stadium in the north-east corner, the Budew Drop Inn in the middle of the north side,
  the Route 3 exit in the north-west. After the ceremony the taxi flies to the west Pokémon
  Center, the one nearer that exit.
- **Fallback walk.** The first Wild Area crossing on foot: east then north through Rolling Fields
  and East Lake Axewell to the gate.
- **Forced scenes.** Sonia at the first Pokémon Center (Rotomi) and again outside; Leon at the lift
  (a held item); the sign-up desk in the stadium, with the first sight of Bede and Rose and a
  **uniform number** to pick; two short League staff scenes pointing at the inn; Sonia at the
  inn's statue; the receptionist, who ends the day (and heals the team); next morning a staff
  member offers a warp to the stadium; the front desk, the (skipped) ceremony; and on the way out
  the League staff member who gives the Flying Taxi.
- **Battles.** Four Team Yell grunts in the inn lobby: two singles, then a Multi Battle beside Hop
  against the last two. Each starts by talking to a grunt and accepting. Then Hop, near the Route 3
  exit.
- **Flying Taxi (milestone item).** Used from the Town Map. From here on a retry or a pre-gym heal
  can start with "taxi to the town's Pokémon Center", a known pose, in place of a walk back, and
  the plan flies wherever [Shortcuts](#shortcuts) says a return can be flown.
- **Risks.** The blackout warp is unproven on this version, and it needs three new things: the
  party swap through the Box Link, a battle lost on purpose (the weak Pokémon must not win: pick
  the wild Pokémon by level, or give it a move that does nothing), and the Meetup Spot NPC's
  choice. Which wild Pokémon stand near the Meetup Spot changes with the weather. If the fallback
  walk is needed: it is several times longer than `02.01`, the area follows the console clock and
  a daily weather (fog, sandstorm and snow hide landmarks; a template cut by day may not match at
  night), holding the stick sideways turns the camera, wanderers give chase, and the first pass
  near some spots opens a "You found a note!" prompt. The uniform number screen is new
  (**uncertain**: whether accepting its default with A is enough).
- **Checkpoints.** `02.02` boards at Crown Tundra Station for the Wild Area Station, so no
  train ride from Wedgehurst is needed. The blackout is cut into four small checkpoints, each
  saved:
  - `03.01-deposit-team`: in the Wild Area Station, the level 65 team (party rows 0, 2, 4) into
    Box 1 through the Box Link, leaving Slowpoke and Sobble.
  - `03.02-pick-up-fence-note`: Sobble into Box 1 too, out to the Meetup Spot, north past Sonia to
    the note by the fence (the route played by hand with padbridge, straightened).
  - `03.03-lose-to-onix`: up-right into the level 26 Onix that wanders there in every weather, lose,
    accept the healer's escort to the foot of Motostoke's stairs, and climb them into the city.
  - `03.04-withdraw-team`: the team back out of Box 1.
  - `03.05-motostoke-sonia`: Pokémon Center scene, back outside, north to the lift, Leon.
  - `03.06-gym-challenge-sign-up`: the lift up, Hop at the stadium's door, the desk and its uniform
    number keypad (a 1, then +), out again to the League staff member pointing at the inn.
  - `03.07-walk-to-inn`: west along the stadium's tier (the inn is at its west end; the lift down
    is not the way) to the second staff scene, then in through the inn's door to the lobby.
  - `03.08-budew-drop-inn`: Slowpoke into Box 1 so Starmie leads, up the left staircase onto the
    carpet, into Team Yell's line, two grunts and the Multi Battle beside Hop, Marnie, then west
    to the desk: check-in, the night, the next morning in the lobby.
  - `03.09-opening-ceremony`: out of the inn, the staff member's escort to the stadium, the desk
    (a check-in, then a second talk through the uniform, the ceremony and Leon, Rose and Hop),
    which leaves the player in the stadium's lobby: a save there before the ceremony reloads by the
    inn's statue.
  - `03.10-hop-at-route-3`: out of the stadium, where staff give the Flying Taxi; the taxi to
    Motostoke's west Pokémon Center (a `fly_taxi` action holds the Town Map's cursor toward it),
    west to Hop and his battle.

### 04. Turffield (Milo)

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
- **Checkpoints.** `04.01-route-3-sonia`, `04.02-route-3-to-mine`, `04.03-galar-mine-bede`,
  `04.04-route-4-to-turffield` (Milo's scene, the Pokémon Center), `04.05-turffield-geoglyph`
  (Sonia, Hop, into the stadium), `04.06-wooloo-herding`, `04.07-milo`.

### 05. Hulbury (Nessa)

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
- **Checkpoints.** `05.01-route-5-hop`, `05.02-route-5-rotom-bike`, `05.03-hulbury-arrival` (Rose,
  the Pokémon Center, the stadium door), `05.04-lighthouse-nessa`, `05.05-water-switches`,
  `05.06-nessa`, `05.07-captains-table`.

### 06. Motostoke (Kabu)

Sources: walkthrough [part 7](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_7)
and [part 8](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_8),
[Galar Mine No. 2](https://bulbapedia.bulbagarden.net/wiki/Galar_Mine_No._2),
[Motostoke Stadium](https://bulbapedia.bulbagarden.net/wiki/Motostoke_Stadium).

- **Walks.** East out of Hulbury into Galar Mine No. 2 and through it. Once out on Motostoke
  Outskirts the taxi flies to Motostoke's west Pokémon Center, the one nearer the inn. The
  speedrun walks a little of the Outskirts first ("branch right and go down after rotating
  trainer"); **uncertain** whether it has to. Fixed camera. Fallback: walk the Outskirts (night)
  west into the upper tier.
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
  like any other). The purple mine needs dark fixtures, and so does the Town Map opened at night
  on the Outskirts. The taxi could also fly from Hulbury itself, but Kabu is first met at the end
  of the mine and the gym may stay closed without it (**uncertain**): the plan walks the mine.
- **Checkpoints.** `06.01-mine-no-2-bede`, `06.02-mine-no-2-team-yell` (Kabu, the exit),
  `06.03-inn-marnie` (the taxi from the Outskirts, Marnie, the night), `06.04-kabu-mission`,
  `06.05-kabu`, `06.06-send-off` (down to the Wild Area gate, Bede and Hop).

### 07. Stow-on-Side (Allister)

Sources: walkthrough [part 9](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_9)
and [part 10](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_10),
[Wild Area](https://bulbapedia.bulbagarden.net/wiki/Wild_Area),
[Stow-on-Side Stadium](https://bulbapedia.bulbagarden.net/wiki/Stow-on-Side_Stadium).

- **Walks.** The blackout warp again ([Shortcuts](#shortcuts)), now to Hammerlocke, which the Fire
  Badge opens: from Motostoke's gate (where 06 ends, after Bede and Hop's scene) taxi to the
  Meetup Spot, swap the party, lose, accept the escort to Hammerlocke, put the team back. The
  speedrun loses right below Motostoke's gate instead, to a Garbodor or a Mudsdale; the Meetup
  Spot keeps one place and one walk for both uses. The player lands at the foot of the dragon-head
  stairs facing south. Then Hammerlocke (stadium straight ahead, the vault in the far west),
  Route 6 with its ladders, Stow-on-Side.
- **Fallback walk.** The second crossing, free camera, on the bike: over the bridge north of North
  Lake Miloch, then Bridge Field, Stony Wilderness and Hammerlocke Hills. Entering from Motostoke
  the camera starts facing south. With the Fire Badge an NPC offers to warp the player to just
  south of the bridge (**uncertain** where he stands).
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
- **Risks.** The blackout warp as in 03; **uncertain** whether the scene with Bede at the stairs
  still plays when the player arrives by warp (the speedrun notes say "after the cutscene, head to
  the castle", so it should). The fallback crossing would be the longest free-camera walk of the
  whole plan, among stronger wanderers than the south. Allister's team is all Ghost: a lead
  whose first move is Normal or Fighting does nothing. If his Cursola has Perish Body, a contact
  move faints the lead three turns later, so the switch prompt has to be handled.
- **Checkpoints.** `07.01-blackout-to-hammerlocke` (to the top of the stairs: Bede, Rose),
  `07.02-hammerlocke-stadium-rose` (and Leon), `07.03-vault-sonia`, `07.04-route-6-team-yell`
  (Hop, Opal), `07.05-route-6-to-stow-on-side`, `07.06-stow-on-side-hop`, `07.07-teacups`,
  `07.08-allister`, `07.09-mural-bede`.

### 08. Ballonlea (Opal)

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
- **Checkpoints.** `08.01-glimwood-tangle-west`, `08.02-glimwood-tangle-east`,
  `08.03-ballonlea-arrival` (Pokémon Center, Marnie), `08.04-opal-audition`, `08.05-opal`,
  `08.06-ride-to-hammerlocke` (Bede, Sonia, Leon, Hop; save at the east gate).

### 09. Circhester (Melony)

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
- **Checkpoints.** `09.01-route-7-hop`, `09.02-route-7-north`, `09.03-route-8-ruins-south`,
  `09.04-route-8-ruins-north`, `09.05-steamdrift-way` (the Double Battle, Circhester's Pokémon
  Center), `09.06-pitfall-mazes` (split after the second maze if long), `09.07-melony`,
  `09.08-heros-bath-hop`.

### 10. Spikemuth (Piers)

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
- **Checkpoints.** `10.01-route-9-team-yell`, `10.02-circhester-bay`, `10.03-outer-spikemuth-marnie`,
  `10.04-spikemuth-gauntlet-west`, `10.05-spikemuth-gauntlet-east`, `10.06-piers`,
  `10.07-route-9-leon`.

### 11. Hammerlocke (Raihan)

Sources: walkthrough [part 14](https://bulbapedia.bulbagarden.net/wiki/Walkthrough:Pok%C3%A9mon_Sword_and_Shield/Part_14),
[Hammerlocke Stadium](https://bulbapedia.bulbagarden.net/wiki/Hammerlocke_Stadium),
[Hammerlocke](https://bulbapedia.bulbagarden.net/wiki/Hammerlocke).

- **Walks.** The Route 9 Tunnel (short, empty, open only now) to the east half of Route 7. After
  Hop's scene at its exit the taxi flies to Hammerlocke's central Pokémon Center (the speedrun
  does this), then a short walk to the front of the stadium. Fixed camera. Fallback: Route 7 west
  over the bridge.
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
  Flygon has Levitate. The taxi could also fly from Route 9 and skip the tunnel, but Hop's scene
  at its exit may be needed (**uncertain**): the plan walks the tunnel.
- **Checkpoints.** `11.01-route-9-tunnel` (Hop), `11.02-taxi-to-hammerlocke` (the scene at the
  stadium), `11.03-vault-double-battles`, `11.04-raihan`, `11.05-eighth-badge` (Hop, Sonia and
  Magnolia; save outside the stadium).

## Battle risks

What can stop "press A" with a level 65 team, in every milestone:

- **The first move runs out of PP or cannot hit.** A gauntlet such as Spikemuth's or a route of
  trainers spends a 5 or 10 PP move quickly, and an immune foe (Ghost against Normal or Fighting,
  Fairy against Dragon, Levitate against Ground) turns every press into a wasted turn. Heal before
  each gym, and choose the lead and its first move by hand once, before `03.02`.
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
| 4 | The gym frame: desk, uniform change, mission start, corridor, leader, badge scene | shared `talk` / `scene` events | 04-11 |
| 5 | Flying Taxi: open the Town Map, pick a visited place, confirm | new `game_action`, Town Map reader | 03-11 (on the route in 03, 06, 07, 11; retries and heals everywhere) |
| 6 | Readers under dark or obscured screens: mines, night, Glimwood Tangle, hail | fixtures and tolerance work on `fade_black`, `dialog`, overworld | 04, 06, 08, 09 |
| 7 | Rotom Bike: mount, bike-speed legs, riding on water | new `game_action`; leg timings | from 05; required in 10 |
| 8 | Ladders | **uncertain**: maybe plain `walk` | 07, 09 |
| 9 | Blackout warp: swap the party through the Box Link, lose a battle on purpose, read the blackout, take the Meetup Spot escort | new `game_action`s (party swap, lost battle), a box reader, `answer` | 03, 07 |
| 11 | Battle beside an ally with points (Kabu's mission) | loop over patches, built on 1 | 06 |
| 11 | Wooloo herding | sweeps with `walk`, else a new `game_action` with a Wooloo reader | 04 |
| 12 | Teacup steering | new `game_action` (stick rotation) | 07 |
| 13 | Pitfall mazes | fixed `walk` legs, else a Trap Detector reader | 09 |
| 14 | Uniform number entry | **uncertain**: maybe A only | 03 |
| 15 | Only if the blackout warp fails: long free-camera crossings that hold under weather and time of day | more `align_camera` landmarks; maybe a heading read from the minimap | 03, 07 |

The water switches (05), Opal's questions (08, with `answer`), the Spikemuth gauntlet (10) and the
vault battles (11, once 1 is done) need no kind of their own.

## Open questions

- Which Pokémon leads, and with which first move? One strong neutral move with high PP would
  remove most of the battle risks; Ghost (06) and Fairy (07) decide what "neutral" must cover.
- Does the Meetup Spot NPC offer the escort without a blackout, and does the blackout warp work on
  1.3.2? One hand test at the Meetup Spot answers both, before `03.02` is written.
- Is the taxi worth using as the start of every checkpoint's retry, or only for heals?
- This page has no issue yet; #17 covers only the story up to the DLC.
