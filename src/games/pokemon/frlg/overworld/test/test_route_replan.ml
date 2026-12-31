(* Unit tests for Route_replan using the real Pallet Town maps loaded by
   Frlg_world (no fakes: Route_replan is pure planning over the map graph). *)

open OUnit2
open Matchers
open Grid_geometry
open Grid_maps
open Frlg_overworld
open Frlg_overworld_fixtures
open Frlg_world

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let error_cause = function Error c -> Some c | Ok _ -> None
let ok_value = function Ok v -> Some v | Error _ -> None
let tile_pos = equal_to ~printer:Tile_pos.to_string
let pallet_place x y = place pallet "PalletTown" x y

let target_legs ~from ~facing map (x, y) =
  let goal : Pokemon_engine.Pose.grid =
    { map; tiles = [ { x; y } ]; facing = None }
  in
  Result.get_ok (Route_target.plan pallet ~from ~facing goal)

let () =
  run_test_tt_main
    ("route_replan"
    >::: [
           ( "rejoin locates the unique sign stop ahead" >:: fun _ ->
             let legs =
               target_legs ~from:(pallet_place 12 9) ~facing:None "PalletTown"
                 (10, 16)
             in
             let first = List.hd legs and rest = List.tl legs in
             let leg = List.hd rest in
             let res =
               Route_replan.rejoin ~log:ignore pallet ~before:(Some first) leg
                 rest
             in
             assert_that res
               (matching
                  (function
                    | Ok ((stop : Connected_maps.place), _) -> Some stop.tile
                    | Error _ -> None)
                  (tile_pos { x = 9; y = 10 })) );
           ( "rejoin replans to the original goal" >:: fun _ ->
             let legs =
               target_legs ~from:(pallet_place 12 9) ~facing:None "PalletTown"
                 (10, 16)
             in
             let first = List.hd legs and rest = List.tl legs in
             let leg = List.hd rest in
             let res =
               Route_replan.rejoin ~log:ignore pallet ~before:(Some first) leg
                 rest
             in
             assert_that res
               (matching
                  (function
                    | Ok (_, replanned) ->
                        let last : Route_replan.leg =
                          List.hd (List.rev replanned)
                        in
                        Some last.finish.tile
                    | Error _ -> None)
                  (tile_pos { x = 10; y = 16 })) );
           ( "rejoin fails leg_blocked when no sign is ahead" >:: fun _ ->
             let legs =
               target_legs ~from:(pallet_place 12 8) ~facing:None "PalletTown"
                 (10, 15)
             in
             let leg = List.hd legs in
             let res =
               Route_replan.rejoin ~log:ignore pallet ~before:None leg legs
             in
             assert_that res
               (matching error_cause
                  (match_cause ~code:(equal_to "leg_blocked") ~detail:__
                     ~repeats:__)) );
           ( "past_trainer rejoins interrupted leg end and reaches goal"
           >:: fun _ ->
             let legs =
               target_legs ~from:(pallet_place 12 9) ~facing:None "PalletTown"
                 (10, 16)
             in
             let res =
               Route_replan.past_trainer pallet (pallet_place 11 9) ~facing:West
                 legs
             in
             assert_that res
               (matching
                  (function
                    | Ok replanned ->
                        let last : Route_replan.leg =
                          List.hd (List.rev replanned)
                        in
                        Some last.finish.tile
                    | Error _ -> None)
                  (tile_pos { x = 10; y = 16 })) );
           ( "past_trainer on empty legs returns empty" >:: fun _ ->
             let res =
               Route_replan.past_trainer pallet (pallet_place 12 9)
                 ~facing:South []
             in
             assert_that res (matching ok_value is_empty) );
         ])
