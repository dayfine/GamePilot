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
  ]

let hidden (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
