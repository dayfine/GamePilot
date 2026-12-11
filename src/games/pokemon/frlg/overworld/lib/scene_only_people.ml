(* Two Island's Joyful Game Corner: the Biker on its door tile (5, 8), shown by
   TwoIsland_JoyfulGameCorner_EventScript_HelpFindLostelleScene. The S.S.
   Anne's rival on the Captain's door (30, 2) of 2F: his hide flag is set at
   the new game (the map's flag_sets) and his scene shows him and takes him
   away; the fork's 00.22 walks through that door after his battle. The Dotted
   Hole's thief on the Sapphire Room's landing (5, 9): the Sapphire's scene
   adds him above the room, slides him down onto (5, 9) and removes him through
   the room's exit (SixIsland_DottedHole_SapphireRoom_EventScript_Sapphire). *)
let flags =
  [
    "FLAG_HIDE_TWO_ISLAND_GAME_CORNER_BIKER";
    "FLAG_HIDE_SS_ANNE_RIVAL";
    "FLAG_HIDE_DOTTED_HOLE_SCIENTIST";
  ]

let hidden (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
