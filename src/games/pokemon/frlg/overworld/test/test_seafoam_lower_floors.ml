(* Seafoam Islands B1F and B2F (pret pokefirered): the walks of
   dex_collection's 28-seafoam-b1f-boulders and 29-seafoam-b2f-boulders, each
   planned on the world a checkpoint starts with (no boulder pushed yet), and
   the holes' landings, which are no warps. *)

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
let b1f x y = place fresh "SeafoamIslands_B1F" x y
let b2f x y = place fresh "SeafoamIslands_B2F" x y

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

(* 28: B1F's east boulder pushed west 2 from (31, 8) into the hole (28, 8). *)
let b1f_east_in = Steps.with_boulder_pushed fresh (b1f 31 8) West 2

(* 29: B2F's west boulder pushed east 2 from (21, 8) into the hole (24, 8). *)
let b2f_west_in = Steps.with_boulder_pushed fresh (b2f 21 8) East 2
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "seafoam_lower_floors"
    [
      case "B2F: the landing from B1F (28, 8) is no warp"
        (fun () -> pressed fresh (b2f 29 9) North)
        "SeafoamIslands_B2F (29, 8) facing north";
      case "B3F: a landing from B2F is no warp"
        (fun () -> pressed fresh (place fresh "SeafoamIslands_B3F" 23 10) North)
        "SeafoamIslands_B3F (23, 9) facing north";
      case "28: round to the east of B1F's east boulder"
        (plan fresh ~from:(b1f 29 8)
           (target ~facing:West "SeafoamIslands_B1F" [ (31, 8) ]))
        "north 1 -> SeafoamIslands_B1F (29, 7) north; east 2 -> \
         SeafoamIslands_B1F (31, 7) east; south 1 -> SeafoamIslands_B1F (31, \
         8) south; face west -> SeafoamIslands_B1F (31, 8) west";
      case "28: up to 1F, below its west hole"
        (plan b1f_east_in ~from:(b1f 29 8)
           (target ~facing:North "SeafoamIslands_1F" [ (21, 9) ]))
        "north 4 -> SeafoamIslands_B1F (29, 4) north; east 2 (warp) -> \
         SeafoamIslands_1F (31, 4) east; south 5 -> SeafoamIslands_1F (31, 9) \
         south; west 5 (to wall) -> SeafoamIslands_1F (26, 9) west; north 4 -> \
         SeafoamIslands_1F (26, 5) north; west 17 -> SeafoamIslands_1F (9, 5) \
         west; south 10 -> SeafoamIslands_1F (9, 15) south; east 12 -> \
         SeafoamIslands_1F (21, 15) east; north 6 -> SeafoamIslands_1F (21, 9) \
         north";
      case "28: to the west of B1F's west boulder"
        (plan b1f_east_in
           ~from:(place fresh "SeafoamIslands_1F" 21 9)
           (target ~facing:East "SeafoamIslands_B1F" [ (21, 8) ]))
        "north 1 (warp) -> SeafoamIslands_B1F (21, 8) south; face east -> \
         SeafoamIslands_B1F (21, 8) east";
      case "28: down the hole to B2F"
        (plan fresh ~from:(b1f 22 8) (target "SeafoamIslands_B2F" [ (22, 7) ]))
        "east 1 (warp) -> SeafoamIslands_B2F (22, 7) south";
      case "29: to the west of B2F's west boulder"
        (plan fresh ~from:(b2f 22 7)
           (target ~facing:East "SeafoamIslands_B2F" [ (21, 8) ]))
        "west 1 (to wall) -> SeafoamIslands_B2F (21, 7) west; south 1 -> \
         SeafoamIslands_B2F (21, 8) south; face east -> SeafoamIslands_B2F \
         (21, 8) east";
      case "29: up to B1F's west ledge"
        (plan b2f_west_in ~from:(b2f 23 8)
           (target "SeafoamIslands_B1F" [ (3, 4) ]))
        "north 4 -> SeafoamIslands_B2F (23, 4) north; west 16 (warp) -> \
         SeafoamIslands_B1F (7, 3) west; west 4 (to wall) -> \
         SeafoamIslands_B1F (3, 3) west; south 1 -> SeafoamIslands_B1F (3, 4) \
         south";
      case "29: down B1F's west side"
        (plan b2f_west_in ~from:(b1f 3 4)
           (target "SeafoamIslands_B1F" [ (3, 12) ]))
        "south 8 -> SeafoamIslands_B1F (3, 12) south";
      case "29: to below B1F's west rock stairs"
        (plan b2f_west_in ~from:(b1f 3 12)
           (target "SeafoamIslands_B1F" [ (8, 12) ]))
        "east 5 -> SeafoamIslands_B1F (8, 12) east";
      case "29: up to 1F, by the east hole"
        (plan b2f_west_in ~from:(b1f 8 12)
           (target ~facing:North "SeafoamIslands_1F" [ (30, 9) ]))
        "north 6 -> SeafoamIslands_B1F (8, 6) north; east 2 (warp) -> \
         SeafoamIslands_1F (10, 6) east; east 8 (to wall) -> SeafoamIslands_1F \
         (18, 6) east; north 1 -> SeafoamIslands_1F (18, 5) north; east 8 (to \
         wall) -> SeafoamIslands_1F (26, 5) east; south 4 -> SeafoamIslands_1F \
         (26, 9) south; east 4 -> SeafoamIslands_1F (30, 9) east; face north \
         -> SeafoamIslands_1F (30, 9) north";
      case "29: to the east of B2F's east boulder"
        (plan b2f_west_in
           ~from:(place fresh "SeafoamIslands_1F" 30 9)
           (target ~facing:West "SeafoamIslands_B2F" [ (31, 8) ]))
        "north 1 (warp) -> SeafoamIslands_B1F (29, 8) south; west 1 (warp) -> \
         SeafoamIslands_B2F (29, 8) south; south 1 -> SeafoamIslands_B2F (29, \
         9) south; east 2 -> SeafoamIslands_B2F (31, 9) east; north 1 -> \
         SeafoamIslands_B2F (31, 8) north; face west -> SeafoamIslands_B2F \
         (31, 8) west";
      case "29: down the hole to B3F"
        (plan fresh ~from:(b2f 28 8) (target "SeafoamIslands_B3F" [ (24, 9) ]))
        "west 1 (warp) -> SeafoamIslands_B3F (24, 9) south";
    ]
