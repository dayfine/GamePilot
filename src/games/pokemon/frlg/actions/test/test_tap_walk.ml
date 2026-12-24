(* Tap_walk's presses as they go out: where one leg ends and the next begins,
   and what the next walk finds. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld
open Frlg_overworld_fixtures
module S = Scripted_screen

(* A bump into a wall, 32 frames; a turn pressed in it steps a tile. *)
let bump_ms = 536

(* Seen on a Switch: turns 496 and 540 ms after the tap into the wall stepped,
   as presses reach the game some frames late. *)
let clear_ms = 600

let start : Pokemon_engine.Pose.observed =
  { at_map = "PalletTown"; at_tile = { x = 6; y = 8 }; faces = Some South }

let config : Checkpoint_game.config =
  {
    world = Frlg_world.pallet;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = Some (Party_roster.of_list []);
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id = None;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

(* The d-pad presses of the legs, then of a route walk's turn to the north. *)
let presses legs =
  let screen = S.create () in
  let t = Checkpoint_state.create config ~start:(Some start) in
  let result =
    S.run screen (fun () ->
        let walked = Tap_walk.walk_legs t legs in
        ignore (Effects.submit (Route_legs.turn_tap North));
        walked)
  in
  assert_that result is_ok;
  List.filter
    (fun (p : S.press) -> List.exists S.is_dpad p.buttons)
    (List.sort
       (fun (a : S.press) (b : S.press) -> compare a.at_ms b.at_ms)
       screen.presses)

(* From each press to the next one that points another way. *)
let gaps_before_turns presses =
  let rec go = function
    | (a : S.press) :: (b :: _ as rest) ->
        if a.buttons = b.S.buttons then go rest
        else (b.at_ms - a.at_ms) :: go rest
    | _ -> []
  in
  go presses

let turns_wait_out_the_bump _ =
  let gaps =
    gaps_before_turns
      (presses
         [
           { direction = South; tiles = 2 };
           { direction = East; tiles = 1 };
           { direction = South; tiles = 1 };
         ])
  in
  assert_that (List.length gaps) (equal_to ~printer:string_of_int 3);
  List.iter
    (fun gap ->
      assert_bool
        (Printf.sprintf "a turn %d ms after a tap, in reach of its %d ms bump"
           gap bump_ms)
        (gap >= clear_ms))
    gaps

let () =
  run_test_tt_main
    ("tap_walk"
    >::: [
           "a turn waits out a bump into a wall, in the legs and after them"
           >:: turns_wait_out_the_bump;
         ])
