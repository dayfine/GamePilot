(* Strength boulders and holes on Seafoam Islands 1F (pret pokefirered): the
   boulders at (22, 12) and (32, 9) block the walk until pushed, a pushed one
   stands where it went, one pushed onto a hole is gone, and a step onto a
   hole drops the player to B1F, facing as they were. The walks are those of
   dex_collection's 27-seafoam-1f-boulders. *)

open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Steps = Frlg_overworld.Frlg_steps
module Route_target = Frlg_overworld.Route_target

let maps =
  [
    "SeafoamIslands_1F";
    "SeafoamIslands_B1F";
    "SeafoamIslands_B2F";
    "SeafoamIslands_B3F";
    "SeafoamIslands_B4F";
    "Route20";
  ]

let fresh = mgba_world maps
let at w x y = place w "SeafoamIslands_1F" x y

let target ?facing map tiles : Pokemon_engine.Pose.grid =
  { map; tiles = List.map (fun (x, y) -> { Tile_pos.x; y }) tiles; facing }

let pressed w from d =
  match Steps.press w from d with
  | None -> "blocked"
  | Some step ->
      Printf.sprintf "%s facing %s" (place_text w step.next)
        (Direction.name step.facing)

let plan w ~from goal () =
  legs_text w (Route_target.plan w ~from ~facing:None goal)

(* The first boulder pushed west 1 from (23, 12), then north 4 from (21, 13)
   into the hole at (21, 8). *)
let first_west = Steps.with_boulder_pushed fresh (at fresh 23 12) West 1
let first_in = Steps.with_boulder_pushed first_west (at fresh 21 13) North 4

(* The second pushed west 2 from (33, 9), then north 1 from (30, 10) into the
   hole at (30, 8). *)
let second_west = Steps.with_boulder_pushed first_in (at fresh 33 9) West 2
let both_in = Steps.with_boulder_pushed second_west (at fresh 30 10) North 1
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "seafoam_boulders"
    [
      case "the first boulder stands in the way"
        (fun () -> pressed fresh (at fresh 22 13) North)
        "blocked";
      case "pushed west, its map tile is free"
        (fun () -> pressed first_west (at fresh 22 13) North)
        "SeafoamIslands_1F (22, 12) facing north";
      case "pushed west, it stands a tile on"
        (fun () -> pressed first_west (at fresh 21 13) North)
        "blocked";
      case "in the hole, it is gone"
        (fun () -> pressed first_in (at fresh 21 10) North)
        "SeafoamIslands_1F (21, 9) facing north";
      case "a step onto the hole drops the player to B1F, facing south"
        (fun () -> pressed first_in (at fresh 21 9) North)
        "SeafoamIslands_B1F (21, 8) facing south";
      case "B1F: a hole's landing is no warp back up"
        (fun () -> pressed fresh (place fresh "SeafoamIslands_B1F" 29 9) North)
        "SeafoamIslands_B1F (29, 8) facing north";
      case "after a map change the fallen boulders stay gone"
        (fun () -> pressed (Steps.boulders_back both_in) (at fresh 30 10) North)
        "SeafoamIslands_1F (30, 9) facing north";
      case "after a map change a boulder not in a hole is back"
        (fun () ->
          pressed (Steps.boulders_back first_west) (at fresh 21 13) North)
        "SeafoamIslands_1F (21, 12) facing north";
      case "from the west entrance to behind the first boulder"
        (plan fresh ~from:(at fresh 6 21)
           (target ~facing:West "SeafoamIslands_1F" [ (23, 12) ]))
        "north 6 (to wall) -> SeafoamIslands_1F (6, 15) north; east 17 (to \
         wall) -> SeafoamIslands_1F (23, 15) east; north 3 -> \
         SeafoamIslands_1F (23, 12) north; face west -> SeafoamIslands_1F (23, \
         12) west";
      case "round the pushed boulder to below it"
        (plan first_west ~from:(at fresh 22 12)
           (target ~facing:North "SeafoamIslands_1F" [ (21, 13) ]))
        "south 1 -> SeafoamIslands_1F (22, 13) south; west 1 -> \
         SeafoamIslands_1F (21, 13) west; face north -> SeafoamIslands_1F (21, \
         13) north";
      case "up the west cave to its north wall"
        (plan first_in ~from:(at fresh 21 9)
           (target "SeafoamIslands_1F" [ (9, 3) ]))
        "south 6 -> SeafoamIslands_1F (21, 15) south; west 12 -> \
         SeafoamIslands_1F (9, 15) west; north 12 (to wall) -> \
         SeafoamIslands_1F (9, 3) north";
      case "to behind the second boulder"
        (plan first_in ~from:(at fresh 9 3)
           (target ~facing:West "SeafoamIslands_1F" [ (33, 9) ]))
        "south 2 -> SeafoamIslands_1F (9, 5) south; east 17 (to wall) -> \
         SeafoamIslands_1F (26, 5) east; south 5 -> SeafoamIslands_1F (26, 10) \
         south; east 7 -> SeafoamIslands_1F (33, 10) east; north 1 -> \
         SeafoamIslands_1F (33, 9) north; face west -> SeafoamIslands_1F (33, \
         9) west";
      case "round it to below it"
        (plan second_west ~from:(at fresh 31 9)
           (target ~facing:North "SeafoamIslands_1F" [ (30, 10) ]))
        "south 1 -> SeafoamIslands_1F (31, 10) south; west 1 -> \
         SeafoamIslands_1F (30, 10) west; face north -> SeafoamIslands_1F (30, \
         10) north";
      case "down the hole to B1F"
        (plan both_in ~from:(at fresh 30 9)
           (target "SeafoamIslands_B1F" [ (29, 8) ]))
        "north 1 (warp) -> SeafoamIslands_B1F (29, 8) south";
    ]
