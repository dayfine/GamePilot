(* Scripted_walk arg decoding and walk execution: fake_game_steps records the
   turns, single-tile taps, and warp waits in place of live Effects. *)

open OUnit2
open Matchers
open Frlg_actions

let obj_of s =
  match Yojson.Safe.from_string s with
  | `Assoc fields -> fields
  | _ -> assert_failure "expected json object"

let decodes_valid_steps _ =
  let args =
    obj_of
      {|{"steps": [{"direction": "north", "tiles": 1, "warp": true},
                   {"direction": "east", "tiles": 2},
                   {"direction": "south", "tiles": 1, "warp": true,
                    "warp_settle_ms": 2500}]}|}
  in
  match Scripted_walk.steps_of_args args with
  | Error (c : Pokemon_engine.Failure.cause) -> assert_failure c.detail
  | Ok steps ->
      assert_that steps
        (equal_to
           [
             {
               Scripted_walk.direction = North;
               tiles = 1;
               warp = true;
               warp_settle_ms = 1500;
             };
             {
               direction = East;
               tiles = 2;
               warp = false;
               warp_settle_ms = 1500;
             };
             {
               direction = South;
               tiles = 1;
               warp = true;
               warp_settle_ms = 2500;
             };
           ])

let rejects_empty_steps _ =
  match Scripted_walk.steps_of_args (obj_of {|{"steps": []}|}) with
  | Ok _ -> assert_failure "expected empty steps to fail"
  | Error (c : Pokemon_engine.Failure.cause) ->
      assert_that c.code (equal_to "bad_args")

let walks_turns_taps_and_warps _ =
  let events = ref [] in
  let add s = events := s :: !events in
  let fake_game_steps : Scripted_walk.game_steps =
    {
      turn = (fun d -> add ("turn " ^ Grid_geometry.Direction.name d));
      walk_tile = (fun d -> add ("tile " ^ Grid_geometry.Direction.name d));
      wait_warp = (fun ms -> add (Printf.sprintf "wait_warp %d" ms));
    }
  in
  Scripted_walk.walk ~log:ignore fake_game_steps ~facing:(Some North)
    [
      { direction = North; tiles = 1; warp = true; warp_settle_ms = 2500 };
      { direction = East; tiles = 2; warp = false; warp_settle_ms = 1500 };
    ];
  assert_that (List.rev !events)
    (equal_to
       [ "tile north"; "wait_warp 2500"; "turn east"; "tile east"; "tile east" ])

let () =
  run_test_tt_main
    ("scripted_walk"
    >::: [
           "decodes valid steps" >:: decodes_valid_steps;
           "rejects empty steps" >:: rejects_empty_steps;
           "walks turns, taps, and warps" >:: walks_turns_taps_and_warps;
         ])
