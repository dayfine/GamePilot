let flags =
  [
    (* Three Island's seven Bikers, north of the coord-event rows 26 and 27
       (data/maps/ThreeIsland/scripts.inc). The islanders beside them
       (FLAG_HIDE_THREE_ISLAND_ANTIBIKERS) stay until Lostelle is home. *)
    "FLAG_HIDE_THREE_ISLAND_BIKERS";
    "FLAG_HIDE_THREE_ISLAND_LONE_BIKER";
    (* Route 12's Snorlax at (14, 70), removed after its battle
       (Route12_EventScript_Snorlax). *)
    "FLAG_HIDE_ROUTE_12_SNORLAX";
    (* Mt. Ember's two Rocket grunts at (41, 40) and (42, 40), the only way to
       the Ruby Path's mouth (42, 39): once both are beaten,
       MtEmber_Exterior_EventScript_DefeatedBothGrunts removes them (their
       removeobject sets the hide flag). *)
    "FLAG_HIDE_MT_EMBER_EXTERIOR_ROCKETS";
    (* Cinnabar Center's Bill at (11, 5): hidden at the new game and removed for
       good once he sails to One Island
       (CinnabarIsland_PokemonCenter_1F_EventScript_Bill). Hiding him lets the
       PC-to-nurse walk align on the table below (11, 6) instead of holding to
       his empty tile; the walk to talk to him approaches (10, 5) from the west
       and never crosses (11, 5). *)
    "FLAG_HIDE_CINNABAR_POKECENTER_BILL";
    (* One Island's Bill at (12, 16), on the harbor's walk: the first arrival
       walks him into the Center and removes him for good
       (OneIsland_EventScript_EnterOneIslandFirstTime). *)
    "FLAG_HIDE_ONE_ISLAND_BILL";
    (* Bill beside Celio on the Center's 1F at (14, 6): his Sevii scene there
       ends with him gone (FLAG_HIDE_ONE_ISLAND_POKECENTER_BILL), and later
       walks to Celio cross his tile. *)
    "FLAG_HIDE_ONE_ISLAND_POKECENTER_BILL";
    (* Cerulean Cave's guard at (1, 13), on the cave's mouth: he leaves once
       the Sevii network is linked (FLAG_HIDE_CERULEAN_CAVE_GUARD), before any
       walk goes there. *)
    "FLAG_HIDE_CERULEAN_CAVE_GUARD";
    (* Birth Island's triangle (meteorite) at (15, 12): every touch moves it
       to the next of sDeoxysCoords, so its map tile is free after the first
       and the puzzle's last steps cross it (BirthIsland_Exterior_EventScript_
       Triangle); where it stands is the plan's to keep. *)
    "FLAG_HIDE_BIRTH_ISLAND_METEORITE";
    (* Ruin Valley's scientist at (24, 25), below the Dotted Hole's door: Lorelei's
       scene in Icefall Cave sets his flag (FourIsland_IcefallCave_Back_EventScript_
       LoreleiRocketsScene). No trigger tile guards him; the story reaches Ruin
       Valley only after that scene, and Cut opens the
       door only from his tile (CutMoveRuinValleyCheck). *)
    "FLAG_HIDE_RUIN_VALLEY_SCIENTIST";
  ]

let hidden (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
