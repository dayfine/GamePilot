(* Sv_walk.Gym_icon_push: the stick follows each read of the Gym icon's
   bearing until a push sees the door's fade; a lost icon keeps the last
   bearing for its grace, then fails, as do no icon at all and the time
   limit. *)

open OUnit2
open Matchers
module Push = Sv_walk.Gym_icon_push

let icon ?(distance_px = 50.) bearing_deg : Sv_readers.Minimap_gym_icon.icon =
  { x = 0.; y = 0.; bearing_deg; distance_px; score = 10. }

(* Icons at [bearing], each read 5 px closer than the last. *)
let closing ?(from = 100.) bearing n =
  List.init n (fun i ->
      Some (icon ~distance_px:(from -. (5. *. float_of_int i)) bearing))

(* Reads [reads] in turn (then nothing); each push takes its hold on the
   clock and sees the door on push number [door_on] (never when [None]).
   Returns the outcome's failure code and the bearings pushed. *)
let pushes ?door_on reads =
  let clock = ref 0. and left = ref reads and pushed = ref [] in
  let read_icon () =
    match !left with
    | r :: rest ->
        left := rest;
        r
    | [] -> None
  in
  let push ~stick:(x, y) ~hold_ms =
    clock := !clock +. float_of_int hold_ms;
    let deg = Float.atan2 x y *. 180. /. Float.pi in
    pushed := Float.round (Float.rem (deg +. 360.) 360.) :: !pushed;
    door_on = Some (List.length !pushed)
  in
  let steps : Push.game_steps =
    {
      read_icon;
      push;
      now = (fun () -> !clock);
      failed = Engine_run.Failure.cause;
      log = ignore;
    }
  in
  let outcome =
    Push.until_door steps
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (outcome, List.rev !pushed)

let float_list =
  equal_to ~printer:(fun l -> String.concat "; " (List.map string_of_float l))

let unit_result = is_ok_and_holds (equal_to ())
let door_failed = is_error_and_holds (equal_to ~printer:Fun.id "door_failed")

let follows_each_bearing _ =
  let outcome, pushed =
    pushes ~door_on:3 [ Some (icon 120.); Some (icon 135.); Some (icon 170.) ]
  in
  assert_that outcome unit_result;
  assert_that pushed (float_list [ 120.; 135.; 170. ])

let keeps_last_bearing_when_lost _ =
  let outcome, pushed = pushes ~door_on:3 [ Some (icon 200.); None; None ] in
  assert_that outcome unit_result;
  assert_that pushed (float_list [ 200.; 200.; 200. ])

(* 400 ms pushes: reads at 400 and 800 ms keep the bearing, the one at
   1200 ms still does (1200 < 1500), the one at 1600 ms fails. *)
let fails_once_lost_past_grace _ =
  let outcome, pushed = pushes [ Some (icon 90.) ] in
  assert_that outcome door_failed;
  assert_that pushed (float_list [ 90.; 90.; 90.; 90. ])

let fails_with_no_icon _ =
  let outcome, pushed = pushes [] in
  assert_that outcome door_failed;
  assert_that pushed (float_list [])

(* The fourth read no closer than the first side-steps right of the
   bearing; the third after that, left. *)
let steps_aside_when_no_closer _ =
  let outcome, pushed =
    pushes ~door_on:9 (List.init 9 (fun _ -> Some (icon 100.)))
  in
  assert_that outcome unit_result;
  assert_that pushed
    (float_list [ 100.; 100.; 100.; 190.; 100.; 100.; 10.; 100.; 100. ])

let fails_at_the_limit _ =
  let outcome, pushed = pushes (closing ~from:1000. 100. 100) in
  assert_that outcome door_failed;
  assert_that (List.length pushed)
    (equal_to ~printer:string_of_int (Push.limit_ms / Push.push_ms))

let stick_angles _ =
  let x, y = Push.stick_of_bearing 90. in
  assert_that x (float_equal ~epsilon:1e-9 1.);
  assert_that y (float_equal ~epsilon:1e-9 0.)

let () =
  run_test_tt_main
    ("gym_icon_push"
    >::: [
           "the stick follows each bearing read until the door"
           >:: follows_each_bearing;
           "a lost icon keeps the last bearing" >:: keeps_last_bearing_when_lost;
           "a lost icon fails after its grace" >:: fails_once_lost_past_grace;
           "no icon at the start fails" >:: fails_with_no_icon;
           "a walk no closer steps aside" >:: steps_aside_when_no_closer;
           "the time limit fails" >:: fails_at_the_limit;
           "bearing 90 is the stick right" >:: stick_angles;
         ])
