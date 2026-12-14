(* Sv_walk.Objective_marker_push: until_shown waits for the marker with a still
   stick, up to 40 s; until_near rides on each read's bearing until 15 px,
   skips a read that jumps 45 px from the last, and coasts the last 75 px on
   one hold; at_battle waits up to 20 s for a battle menu and tells the
   Titan's from a wild one by the ball button. *)

open OUnit2
open Matchers
module Push = Sv_walk.Objective_marker_push

let icon ?(bearing_deg = 90.) distance_px : Sv_readers.Minimap_gym_icon.icon =
  { x = 0.; y = 0.; bearing_deg; distance_px; score = 10. }

(* A scripted game: [icons] read in turn (then nothing), [slots] the battle
   menu's reads in turn (then nothing), a ball button when [wild]; each push
   takes its hold on the clock and sees the overworld leave on push number
   [left_on]. Returns the steps and the holds pushed (ms, still or not). *)
let fake_game_steps ?(icons = []) ?(slots = []) ?(wild = false) ?left_on () =
  let clock = ref 0. and icons = ref icons and slots = ref slots in
  let pushed = ref [] in
  let next queue =
    match !queue with
    | r :: rest ->
        queue := rest;
        r
    | [] -> None
  in
  let push ~stick:(x, y) ~hold_ms =
    clock := !clock +. float_of_int hold_ms;
    pushed := (hold_ms, x = 0. && y = 0.) :: !pushed;
    left_on = Some (List.length !pushed)
  in
  let failed = Engine_run.Failure.cause in
  let steps : Push.game_steps =
    {
      marker =
        {
          read_icon = (fun () -> next icons);
          push;
          now = (fun () -> !clock);
          failed;
          log = ignore;
        };
      read_battle_slot = (fun () -> next slots);
      read_wild_battle = (fun () -> wild);
      failed;
      log = ignore;
    }
  in
  (steps, clock, fun () -> List.rev !pushed)

let code result =
  Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) result

let ok = is_ok_and_holds (equal_to ())
let fails_with c = is_error_and_holds (equal_to ~printer:Fun.id c)

let shown_after_two_polls _ =
  let steps, _, pushed =
    fake_game_steps ~icons:[ None; None; Some (icon 120.) ] ()
  in
  assert_that (code (Push.until_shown steps)) ok;
  assert_that (pushed ()) (equal_to [ (500, true); (500, true) ])

let shown_never_fails_after_40_s _ =
  let steps, clock, _ = fake_game_steps () in
  assert_that
    (code (Push.until_shown steps))
    (fails_with "objective_marker_not_shown");
  assert_that !clock (equal_to ~printer:string_of_float 40_000.)

let shown_ends_when_the_overworld_leaves _ =
  let steps, _, _ = fake_game_steps ~left_on:3 () in
  assert_that (code (Push.until_shown steps)) ok

let near_rides_until_15_px _ =
  let steps, _, pushed =
    fake_game_steps
      ~icons:
        [ Some (icon 120.); Some (icon 90.); Some (icon 50.); Some (icon 14.) ]
      ()
  in
  assert_that (code (Push.until_near steps)) ok;
  assert_that (pushed ())
    (equal_to [ (400, false); (400, false); (400, false) ])

let near_with_no_marker_fails _ =
  let steps, _, _ = fake_game_steps () in
  assert_that
    (code (Push.until_near steps))
    (fails_with "objective_marker_not_near")

(* 160 px then 14 px: the 14 jumps 146 px, another orange mark (the
   destination's flag), so it is not taken as arrival and the ride, lost,
   fails. *)
let near_skips_a_jump _ =
  let steps, _, _ =
    fake_game_steps ~icons:[ Some (icon 160.); Some (icon 14.) ] ()
  in
  assert_that
    (code (Push.until_near steps))
    (fails_with "objective_marker_not_near")

(* Lost within 75 px: one hold of 46 ms a pixel on the last bearing. *)
let near_coasts_the_last_75_px _ =
  let steps, _, pushed = fake_game_steps ~icons:[ Some (icon 60.) ] () in
  assert_that (code (Push.until_near steps)) ok;
  assert_that (pushed ()) (equal_to [ (400, false); (2760, false) ])

(* The Titan's intro scene before its menu: polled every second. *)
let battle_after_an_intro _ =
  let steps, clock, _ =
    fake_game_steps ~slots:(List.init 8 (fun _ -> None) @ [ Some 0 ]) ()
  in
  assert_that (code (Push.at_battle steps)) ok;
  assert_that !clock (equal_to ~printer:string_of_float 8_000.)

let no_battle_in_20_s_fails _ =
  let steps, clock, _ = fake_game_steps () in
  assert_that (code (Push.at_battle steps)) (fails_with "battle_not_started");
  assert_that !clock (equal_to ~printer:string_of_float 20_000.)

let a_wild_battle_is_not_the_titans _ =
  let steps, _, _ = fake_game_steps ~slots:[ Some 0 ] ~wild:true () in
  assert_that (code (Push.at_battle steps)) (fails_with "battle_not_started")

let () =
  run_test_tt_main
    ("objective_marker_push"
    >::: [
           "the marker shows after two polls" >:: shown_after_two_polls;
           "no marker in 40 s fails" >:: shown_never_fails_after_40_s;
           "the overworld leaving ends the wait"
           >:: shown_ends_when_the_overworld_leaves;
           "a ride on the marker's bearing until 15 px"
           >:: near_rides_until_15_px;
           "no marker at the start fails" >:: near_with_no_marker_fails;
           "a read that jumps 45 px is not taken" >:: near_skips_a_jump;
           "the last 75 px are one hold" >:: near_coasts_the_last_75_px;
           "a battle menu after the Titan's intro" >:: battle_after_an_intro;
           "no battle menu in 20 s fails" >:: no_battle_in_20_s_fails;
           "a ball button is a wild battle" >:: a_wild_battle_is_not_the_titans;
         ])
