(* Two people a scene takes away (Scene_removed_people), on tiles the Sevii
   walks cross: Bill beside Celio on One Island's Center 1F (14, 6), and the
   guard at Cerulean Cave's mouth (1, 13). A step onto each tile plans in the
   runner's world, where they are gone, and fails in a world that keeps them,
   as before their scenes. *)

open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target

let names = [ "OneIsland_PokemonCenter_1F"; "CeruleanCity" ]

(* The runner's world: both are gone. *)
let after = mgba_world names

(* Before their scenes: both still stand. *)
let before =
  world ~edge_stalls:false ~rock_stairs
    ~hidden:Frlg_overworld.Scene_only_people.hidden names

let step w ~from:(map, x, y) (gx, gy) () =
  let goal : Pokemon_engine.Pose.grid =
    { map; tiles = [ { x = gx; y = gy } ]; facing = None }
  in
  match
    Route_target.plan w ~from:(place w map x y) ~facing:(Some Direction.North)
      goal
  with
  | Ok legs -> legs_text w (Ok legs)
  | Error _ -> "blocked"

let case name input expectation = { Table_test.name; input; expectation }
let bill = ("OneIsland_PokemonCenter_1F", 14, 7)
let guard = ("CeruleanCity", 1, 14)

let () =
  Table_test.run "scene_removed_people"
    [
      case "Bill's tile, after his scene"
        (step after ~from:bill (14, 6))
        "north 1 (to wall) -> OneIsland_PokemonCenter_1F (14, 6) north";
      case "Bill's tile, before it" (step before ~from:bill (14, 6)) "blocked";
      case "the cave guard's tile, after he leaves"
        (step after ~from:guard (1, 13))
        "north 1 -> CeruleanCity (1, 13) north";
      case "the cave guard's tile, before it"
        (step before ~from:guard (1, 13))
        "blocked";
    ]
