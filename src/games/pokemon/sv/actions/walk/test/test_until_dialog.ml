(* Sv_walk.Story_walk.until_dialog: forward to a dialog box in one hold raced
   against the screen, with no release between holds; the hold stopped at the
   dialog box; a wild battle met between holds, its time not counted; a
   battle's intro stepped as before; a walk with no minimap yet held too; and
   the timeout's text.

   Fakes: [fake_game_steps] walks a fake player whose screen is a function of
   the time walked: [race] advances it one 100 ms frame at a time until its
   [stop] reads or the batch's time runs out; [submit] (a step) advances it by
   the step's time. *)

open OUnit2
open Matchers
module SW = Sv_walk.Story_walk

let frame_ms = 100.

let batch_ms cs =
  List.fold_left
    (fun acc -> function
      | Wire.Press { hold_ms; cooldown_ms; _ } -> acc + hold_ms + cooldown_ms
      | Wire.Wait { wait_ms } -> acc + wait_ms)
    0 cs

(* Every command tilts the left stick and none ends in a release. *)
let held_throughout cs =
  cs <> []
  && List.for_all
       (function
         | Wire.Press { left_stick = Some _; cooldown_ms = 0; _ } -> true
         | _ -> false)
       cs

type fake = {
  clock : float ref;  (** The daemon's clock. *)
  walked : float ref;  (** Time the stick was held, battles aside. *)
  races : Wire.command list list ref;  (** Raced batches, latest first. *)
  steps_sent : Wire.command list list ref;  (** Submitted steps. *)
}

let fake () =
  { clock = ref 0.; walked = ref 0.; races = ref []; steps_sent = ref [] }

let advance f ms =
  f.clock := !(f.clock) +. ms;
  f.walked := !(f.walked) +. ms

let fake_race f ~screen cs ~stop =
  f.races := cs :: !(f.races);
  let rec go left =
    if left <= 0. then false
    else (
      advance f frame_ms;
      stop (screen ()) || go (left -. frame_ms))
  in
  go (float_of_int (batch_ms cs))

let fake_game_steps f ~screen : SW.game_steps =
  {
    read_screen = screen;
    submit =
      (fun cs ->
        f.steps_sent := cs :: !(f.steps_sent);
        advance f (float_of_int (batch_ms cs)));
    now = (fun () -> !(f.clock));
    failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
  }

let walking : SW.screen = { dialog = false; overworld = true }
let talk : SW.screen = { dialog = true; overworld = false }
let battle : SW.screen = { dialog = false; overworld = false }

(* A dialog box 7.3 s in: one hold of the whole 20 s, released at the box. *)
let one_hold_to_the_dialog mode _ =
  let f = fake () in
  let screen () = if !(f.walked) >= 7_300. then talk else walking in
  let steps = fake_game_steps f ~screen in
  assert_that
    (SW.until_dialog ~race:(fake_race f ~screen) steps mode ~limit_ms:20_000)
    (equal_to (Ok ()));
  assert_that (List.length !(f.races)) (equal_to ~printer:string_of_int 1);
  assert_that (List.length !(f.steps_sent)) (equal_to ~printer:string_of_int 0);
  assert_that
    (List.for_all held_throughout !(f.races))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (batch_ms (List.hd !(f.races)))
    (equal_to ~printer:string_of_int 20_000);
  assert_that !(f.walked) (equal_to ~printer:string_of_float 7_300.)

(* Walking for a talk 20 s at most: 5 s in a wild battle shows, met in 30 s;
   5 s more, another, met in 30 s; then 5 s more to the dialog. Each battle
   stops the hold; the next hold is the walking time left, the 65 s in battles
   not counted. *)
let over_two_battles _ =
  let f = fake () and met = ref 0 in
  let battle_at = [ 5_000.; 10_000. ] and dialog_at = 15_000. in
  let in_battle () =
    List.length (List.filter (fun t -> !(f.walked) >= t) battle_at) > !met
  in
  let screen () =
    if in_battle () then battle
    else if !(f.walked) >= dialog_at then talk
    else walking
  in
  let steps = fake_game_steps f ~screen in
  let meet_battle () =
    if in_battle () then (
      incr met;
      f.clock := !(f.clock) +. 30_000.;
      Ok true)
    else Ok false
  in
  assert_that
    (SW.until_dialog ~meet_battle ~race:(fake_race f ~screen) steps Directional
       ~limit_ms:20_000)
    (equal_to (Ok ()));
  assert_that !met (equal_to ~printer:string_of_int 2);
  assert_that (List.length !(f.steps_sent)) (equal_to ~printer:string_of_int 0);
  assert_that
    (List.rev_map batch_ms !(f.races))
    (equal_to ~printer:[%show: int list] [ 20_000; 15_000; 10_000 ]);
  assert_that !(f.walked) (equal_to ~printer:string_of_float dialog_at)

(* A battle's intro takes the overworld 2 s before its menu shows: the hold
   stops, steps of 500 ms then 160 ms released are sent until the menu is met,
   then one hold walks on to the dialog. *)
let battle_intro_steps _ =
  let f = fake () and met = ref false and intro_from = ref None in
  let screen () =
    if !met && !(f.walked) >= 8_000. then talk
    else if (not !met) && !(f.walked) >= 3_000. then (
      if Option.is_none !intro_from then intro_from := Some !(f.clock);
      battle)
    else walking
  in
  let menu_shows () =
    match !intro_from with Some t -> !(f.clock) -. t >= 2_000. | None -> false
  in
  let meet_battle () =
    if (not !met) && menu_shows () then (
      met := true;
      Ok true)
    else Ok false
  in
  let steps = fake_game_steps f ~screen in
  assert_that
    (SW.until_dialog ~meet_battle ~race:(fake_race f ~screen) steps Directional
       ~limit_ms:20_000)
    (equal_to (Ok ()));
  assert_that !met (equal_to ~printer:string_of_bool true);
  assert_that (List.length !(f.races)) (equal_to ~printer:string_of_int 2);
  assert_that
    (List.map batch_ms !(f.steps_sent))
    (equal_to ~printer:[%show: int list] [ 660; 660; 660; 660 ])

(* No minimap yet (a house before the Rotom Phone), at a tilt left: one hold
   at that tilt to the dialog box 4 s in, no step; a minimap showing 1 s in
   stops it, and the next hold watches the overworld. *)
let no_minimap_yet ~minimap_at _ =
  let f = fake () in
  let screen () : SW.screen =
    if !(f.walked) >= 4_000. then talk
    else { dialog = false; overworld = !(f.walked) >= minimap_at }
  in
  let steps = fake_game_steps f ~screen in
  assert_that
    (SW.until_dialog ~stick:(-1., 0.) ~race:(fake_race f ~screen) steps
       Directional ~limit_ms:60_000)
    (equal_to (Ok ()));
  assert_that (List.length !(f.steps_sent)) (equal_to ~printer:string_of_int 0);
  assert_that (List.length !(f.races))
    (equal_to ~printer:string_of_int (if minimap_at < 4_000. then 2 else 1));
  assert_that
    (List.for_all
       (List.for_all (function
         | Wire.Press { left_stick; _ } ->
             left_stick = Result.to_option (Wire.stick (-1.) 0.)
         | Wire.Wait _ -> false))
       !(f.races))
    (equal_to ~printer:string_of_bool true);
  assert_that !(f.walked) (equal_to ~printer:string_of_float 4_000.)

let battle_failure_ends_it _ =
  let f = fake () in
  let screen () = battle in
  let steps = fake_game_steps f ~screen in
  let race _ ~stop:_ = assert_failure "no hold in a battle" in
  let meet_battle () =
    Error (Engine_run.Failure.cause "blacked_out" "the party blacked out")
  in
  match
    SW.until_dialog ~meet_battle ~race steps Directional ~limit_ms:20_000
  with
  | Ok () -> assert_failure "expected blacked_out"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "blacked_out")

let no_dialog_fails _ =
  let f = fake () in
  let screen () = walking in
  let steps = fake_game_steps f ~screen in
  match
    SW.until_dialog ~race:(fake_race f ~screen) steps Directional
      ~limit_ms:20_000
  with
  | Ok () -> assert_failure "expected walk_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "walk_failed");
      assert_that c.detail
        (equal_to "no dialog box within 20 s of walking forward.");
      assert_that (List.length !(f.races)) (equal_to ~printer:string_of_int 1)

let () =
  run_test_tt_main
    ("SV until_dialog"
    >::: [
           "one hold, no release, stopped at the dialog box"
           >:: one_hold_to_the_dialog Directional;
           "with A tapped: one hold, no release, stopped at the dialog box"
           >:: one_hold_to_the_dialog Directional_spam_a;
           "two wild battles stop the hold, their time not counted"
           >:: over_two_battles;
           "a battle's intro is stepped through until its menu is met"
           >:: battle_intro_steps;
           "no minimap yet: one hold at the tilt to the dialog box"
           >:: no_minimap_yet ~minimap_at:infinity;
           "a minimap showing stops the hold, the next one watches it"
           >:: no_minimap_yet ~minimap_at:1_000.;
           "a battle's failure ends the walk" >:: battle_failure_ends_it;
           "no dialog box: walk_failed with the same text" >:: no_dialog_fails;
         ])
