(* Seafoam Islands B3F and B4F (pret pokefirered), their currents stopped:
   the walks of dex_collection's 30-seafoam-b3f-boulders and
   31-seafoam-articuno-front, each planned on the world a checkpoint starts
   with. *)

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
let b3f x y = place fresh "SeafoamIslands_B3F" x y
let b4f x y = place fresh "SeafoamIslands_B4F" x y

let target ?facing map tiles : Pokemon_engine.Pose.grid =
  { map; tiles = List.map (fun (x, y) -> { Tile_pos.x; y }) tiles; facing }

let plan w ~from goal () =
  legs_text w (Route_target.plan w ~from ~facing:None goal)

let push w (x, y) d n = Steps.with_boulder_pushed w (b3f x y) d n

(* 30's pushes, in order: the west boulder (6, 17) south into (6, 18); the
   one at (13, 16) north 2 out of the way; (12, 16) south 1, then west 3 under
   (9, 16); (9, 16) west 1 out of the way; then (9, 17) south into (9, 18). *)
let w1 = push fresh (6, 16) South 1
let w2 = push w1 (13, 17) North 2
let w3 = push w2 (12, 15) South 1
let w4 = push w3 (13, 17) West 3
let w5 = push w4 (10, 16) West 1
let w6 = push w5 (9, 16) South 1
let b3 = "SeafoamIslands_B3F"
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "seafoam_b3f_b4f"
    [
      case "30: off the water and up onto the middle ledge"
        (plan fresh ~from:(b3f 24 9) (target b3 [ (17, 7) ]))
        "south 4 (to wall) -> SeafoamIslands_B3F (24, 13) south; west 4 -> \
         SeafoamIslands_B3F (20, 13) west; north 3 -> SeafoamIslands_B3F (20, \
         10) north; north 3 (to wall) -> SeafoamIslands_B3F (20, 7) north; \
         west 3 -> SeafoamIslands_B3F (17, 7) west";
      case "30: to above the west boulder"
        (plan fresh ~from:(b3f 21 10) (target ~facing:South b3 [ (6, 16) ]))
        "north 3 (to wall) -> SeafoamIslands_B3F (21, 7) north; west 4 -> \
         SeafoamIslands_B3F (17, 7) west; south 9 (to wall) -> \
         SeafoamIslands_B3F (17, 16) south; east 3 -> SeafoamIslands_B3F (20, \
         16) east; south 3 (to wall) -> SeafoamIslands_B3F (20, 19) south; \
         west 12 (to wall) -> SeafoamIslands_B3F (8, 19) west; north 3 (to \
         wall) -> SeafoamIslands_B3F (8, 16) north; west 2 -> \
         SeafoamIslands_B3F (6, 16) west; face south -> SeafoamIslands_B3F (6, \
         16) south";
      case "30: below the boulder at (13, 16)"
        (plan w1 ~from:(b3f 6 17) (target ~facing:North b3 [ (13, 17) ]))
        "north 1 (to wall) -> SeafoamIslands_B3F (6, 16) north; east 2 -> \
         SeafoamIslands_B3F (8, 16) east; south 1 -> SeafoamIslands_B3F (8, \
         17) south; east 5 (to wall) -> SeafoamIslands_B3F (13, 17) east; face \
         north -> SeafoamIslands_B3F (13, 17) north";
      case "30: above the boulder at (12, 16)"
        (plan w2 ~from:(b3f 13 15) (target ~facing:South b3 [ (12, 15) ]))
        "west 1 (to wall) -> SeafoamIslands_B3F (12, 15) west; face south -> \
         SeafoamIslands_B3F (12, 15) south";
      case "30: east of it, now at (12, 17)"
        (plan w3 ~from:(b3f 12 16) (target ~facing:West b3 [ (13, 17) ]))
        "east 1 (to wall) -> SeafoamIslands_B3F (13, 16) east; south 1 (to \
         wall) -> SeafoamIslands_B3F (13, 17) south; face west -> \
         SeafoamIslands_B3F (13, 17) west";
      case "30: east of the boulder at (9, 16)"
        (plan w4 ~from:(b3f 10 17) (target ~facing:West b3 [ (10, 16) ]))
        "north 1 (to wall) -> SeafoamIslands_B3F (10, 16) north; face west -> \
         SeafoamIslands_B3F (10, 16) west";
      case "30: down the hole (9, 18) to B4F"
        (plan w6 ~from:(b3f 9 17) (target "SeafoamIslands_B4F" [ (9, 17) ]))
        "south 1 (warp) -> SeafoamIslands_B4F (9, 17) south";
      case "31: from the landing to below Articuno"
        (plan fresh ~from:(b4f 9 17)
           (target ~facing:North "SeafoamIslands_B4F" [ (9, 3) ]))
        "north 12 (to wall) -> SeafoamIslands_B4F (9, 5) north; east 1 -> \
         SeafoamIslands_B4F (10, 5) east; north 1 -> SeafoamIslands_B4F (10, \
         4) north; north 1 -> SeafoamIslands_B4F (10, 3) north; west 1 -> \
         SeafoamIslands_B4F (9, 3) west; face north -> SeafoamIslands_B4F (9, \
         3) north";
    ]
