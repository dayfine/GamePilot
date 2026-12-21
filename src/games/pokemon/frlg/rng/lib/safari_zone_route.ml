(* Continue clears the Safari flag (pokefirered overworld.c,
   Overworld_ResetStateOnContinue), so a reset always boots outside a Safari
   session. The fork adds 1500 ms for the Japanese dialog. *)

(* The Safari Zone's grass areas, from PokemonFRLG_WildRng.cpp (see the
   .mli). *)

type area = Center | East | North | West

let all = [ Center; East; North; West ]

let locations =
  [
    ("safari_zone_entrance", Center);
    ("safari_zone_area_1_east", East);
    ("safari_zone_area_2_north", North);
    ("safari_zone_area_3_west", West);
  ]

let of_location location = List.assoc_opt location locations
let is_safari_location location = Option.is_some (of_location location)

let name = function
  | Center -> "center"
  | East -> "east"
  | North -> "north"
  | West -> "west"

let entrance_ms = 20000
