(* Two Island's Joyful Game Corner: the Biker on its door tile (5, 8), shown by
   TwoIsland_JoyfulGameCorner_EventScript_HelpFindLostelleScene. *)
let flags = [ "FLAG_HIDE_TWO_ISLAND_GAME_CORNER_BIKER" ]

let hidden (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
