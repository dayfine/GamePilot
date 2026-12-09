(* A plan's legs given by hand (Fixed_legs) as the walk's legs, on Pallet Town:
   each plan leg its own walk leg, a door's warp taken, a wall or a leg of no
   tiles refused. *)

open Frlg_overworld_fixtures
open Frlg_world

let leg direction tiles : Pokemon_engine.Pokemon_action.leg =
  { direction; tiles }

let plan ~from legs () =
  legs_text pallet (Frlg_overworld.Fixed_legs.plan pallet ~from legs)

let case name input expectation = { Table_test.name; input; expectation }
let below_the_house = place pallet "PalletTown" 6 9

let () =
  Table_test.run "fixed_legs"
    [
      case "north 2: onto the door and in"
        (plan ~from:below_the_house [ leg North 2 ])
        "north 2 (warp) -> PalletTown_PlayersHouse_1F (4, 8) north";
      case "east 1, east 2: kept apart"
        (plan ~from:below_the_house [ leg East 1; leg East 2 ])
        "east 1 -> PalletTown (7, 9) east; east 2 -> PalletTown (9, 9) east";
      case "south 2: a wall after one"
        (plan ~from:below_the_house [ leg South 2 ])
        "error: no step south from (6, 10)";
      case "a leg of no tiles"
        (plan ~from:below_the_house [ leg West 0 ])
        "error: a leg west of 0 tiles";
    ]
