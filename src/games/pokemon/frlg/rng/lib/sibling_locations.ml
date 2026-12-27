(* Seven copies of one room, each with its own Unown letters. *)
let tanoby_chambers =
  [
    "tanoby_ruins_dilford_chamber";
    "tanoby_ruins_liptoo_chamber";
    "tanoby_ruins_monean_chamber";
    "tanoby_ruins_rixy_chamber";
    "tanoby_ruins_scufib_chamber";
    "tanoby_ruins_viapois_chamber";
    "tanoby_ruins_weepth_chamber";
  ]

let of_location location =
  if List.mem location tanoby_chambers then
    List.filter (( <> ) location) tanoby_chambers
  else []
