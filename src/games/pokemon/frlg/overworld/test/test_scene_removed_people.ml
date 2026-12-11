(* Two people a scene takes away (Scene_removed_people), on tiles the Sevii
   walks cross: Bill beside Celio on One Island's Center 1F (14, 6), and the
   guard at Cerulean Cave's mouth (1, 13). A step onto each tile plans in the
   runner's world, where they are gone, and fails in a world that keeps them,
   as before their scenes. *)

open OUnit2
open Matchers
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

let bill = ("OneIsland_PokemonCenter_1F", 14, 7)
let guard = ("CeruleanCity", 1, 14)

(* The legs from [from], facing north, to the tile [(gx, gy)] on its map. *)
let step w ~from:(map, x, y) (gx, gy) =
  let goal : Pokemon_engine.Pose.grid =
    { map; tiles = [ { x = gx; y = gy } ]; facing = None }
  in
  Route_target.plan w ~from:(place w map x y) ~facing:(Some Direction.North)
    goal

(* Where the last leg leaves the player, and facing which way. *)
let last_end (legs : Grid_maps.Connected_maps.place Grid_planning.Leg.t list) =
  match List.rev legs with
  | leg :: _ -> Some (leg.finish, leg.facing_after)
  | [] -> None

(* Planned, ending on [map]'s [(x, y)] facing north. *)
let ends_north_on w map (x, y) =
  is_ok_and_holds
    (matching last_end
       (pair
          (equal_to ~printer:(place_text w) (place w map x y))
          (equal_to ~printer:Direction.name Direction.North)))

let tests =
  [
    ( "Bill's tile, after his scene" >:: fun _ ->
      assert_that
        (step after ~from:bill (14, 6))
        (ends_north_on after "OneIsland_PokemonCenter_1F" (14, 6)) );
    ( "Bill's tile, before it" >:: fun _ ->
      assert_that (step before ~from:bill (14, 6)) is_error );
    ( "the cave guard's tile, after he leaves" >:: fun _ ->
      assert_that
        (step after ~from:guard (1, 13))
        (ends_north_on after "CeruleanCity" (1, 13)) );
    ( "the cave guard's tile, before it" >:: fun _ ->
      assert_that (step before ~from:guard (1, 13)) is_error );
  ]

let () = run_test_tt_main ("scene_removed_people" >::: tests)
