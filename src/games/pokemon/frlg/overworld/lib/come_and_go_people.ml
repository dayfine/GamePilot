let flags =
  [
    (* Vermilion's aide of Oak's at (25, 7): Lt. Surge's defeat shows him
       (VermilionCity_Gym/scripts.inc clears the flag), and the talk with him
       sends him away for good (VermilionCity/scripts.inc sets it). *)
    "FLAG_HIDE_VERMILION_CITY_OAKS_AIDE";
  ]

let listed (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
