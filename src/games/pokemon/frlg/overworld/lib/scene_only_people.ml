(* Two Island's Joyful Game Corner: the Biker on its door tile (5, 8), shown by
   TwoIsland_JoyfulGameCorner_EventScript_HelpFindLostelleScene. The S.S.
   Anne's rival on the Captain's door (30, 2) of 2F: his hide flag is set at
   the new game (the map's flag_sets) and his scene shows him and takes him
   away; the fork's 00.22 walks through that door after his battle. *)
let flags =
  [ "FLAG_HIDE_TWO_ISLAND_GAME_CORNER_BIKER"; "FLAG_HIDE_SS_ANNE_RIVAL" ]

let hidden (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
