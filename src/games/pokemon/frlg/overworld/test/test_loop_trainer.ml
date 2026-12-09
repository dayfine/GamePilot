(* Trainer_sight for a trainer who walks a loop (a walk sequence): Mt. Ember's
   Crush Girl Jocelyn, whose loop runs round (22, 35)-(27, 38). Seen on (25, 38)
   from the stairs below, she walked up beside the player on the loop's bottom
   row: the tile north, inside the loop, is not where she stands, and the walk
   north goes on through it. *)

open Grid_geometry
open Frlg_overworld_fixtures
module Trainer_sight = Frlg_overworld.Trainer_sight

let map = "MtEmber_Exterior"
let w = Frlg_world.mgba_world [ map ]
let jocelyn : Trainer_sight.trainer = { map = 0; at = { x = 22; y = 35 } }

let stands_beside (x, y) () =
  let at = Frlg_world.place w map x y in
  let jocelyn = { jocelyn with map = at.map } in
  Trainer_sight.walked_up w jocelyn at
  |> List.map (fun (p : Grid_maps.Connected_maps.place) ->
         Tile_pos.to_string p.tile)
  |> String.concat " "

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "loop_trainer"
    [
      case "seen on (25, 38): she stands on the loop, west or east"
        (stands_beside (25, 38))
        "(24, 38) (26, 38)";
    ]
