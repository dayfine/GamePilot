let flags =
  [
    (* Vermilion's aide of Oak's at (25, 7): Lt. Surge's defeat shows him
       (VermilionCity_Gym/scripts.inc clears the flag), and once the player has
       talked to him he is gone from the next visit to the city on
       (VermilionCity/scripts.inc hides him on entry). *)
    "FLAG_HIDE_VERMILION_CITY_OAKS_AIDE";
  ]

let listed (o : Grid_maps.Map_features.map_object) =
  match o.hide_flag with Some flag -> List.mem flag flags | None -> false
