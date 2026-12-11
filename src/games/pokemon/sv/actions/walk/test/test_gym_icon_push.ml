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
let pushes ?(aim_offset_px = (0., 0.)) ?door_on reads =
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
    Push.until_door ~aim_offset_px steps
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

(* The icon 20 px right of the player and an aim 20 px above it: the push
   is up and right. *)
let aims_at_the_offset _ =
  let outcome, pushed =
    pushes ~aim_offset_px:(0., -20.) ~door_on:1
      [ Some (icon ~distance_px:20. 90.) ]
  in
  assert_that outcome unit_result;
  assert_that pushed (float_list [ 45. ])

(* Within a few pixels of the aim the next pushes hold the last bearing
   rather than turn on a read that close. *)
let holds_bearing_near_the_aim _ =
  let outcome, pushed =
    pushes ~aim_offset_px:(-10., 0.) ~door_on:3
      [
        Some (icon ~distance_px:20. 90.);
        Some (icon ~distance_px:12. 80.);
        Some (icon ~distance_px:11. 100.);
      ]
  in
  assert_that outcome unit_result;
  assert_that pushed (float_list [ 90.; 90.; 90. ])

(* A minimap world: the player moves 3 px per push along the stick; the
   door is 2 px about [door] (from the icon, minimap px, y down); the
   player's dot hides the icon within 10 px. *)
let walk_world ~aim_offset_px ~start ~door =
  let px, py = start and dx, dy = door in
  let pos = ref (px, py) and pushed = ref 0 and clock = ref 0. in
  let read_icon () =
    let x, y = !pos in
    let ix = -.x and iy = -.y in
    let d = Float.hypot ix iy in
    if d < 10. then None
    else
      let deg = Float.atan2 ix (-.iy) *. 180. /. Float.pi in
      Some (icon ~distance_px:d (Float.rem (deg +. 360.) 360.))
  in
  let push ~stick:(sx, sy) ~hold_ms =
    clock := !clock +. float_of_int hold_ms;
    incr pushed;
    let x, y = !pos in
    let x = x +. (3. *. sx) and y = y -. (3. *. sy) in
    pos := (x, y);
    Float.hypot (x -. dx) (y -. dy) <= 2.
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
  Push.until_door ~aim_offset_px steps
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

(* From an icon at 105 deg, 40 px, a door 11 px left of and 6.5 px above
   the icon: straight at the icon misses it, aimed at it enters. *)
let from_105 = (-38.6, -10.4)
let doors = (-10.5, -6.5)

let icon_centre_misses_the_doors _ =
  assert_that
    (walk_world ~aim_offset_px:(0., 0.) ~start:from_105 ~door:doors)
    door_failed

let aimed_at_the_doors_enters _ =
  assert_that
    (walk_world ~aim_offset_px:(-9., -7.) ~start:from_105 ~door:doors)
    unit_result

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
           "an aim offset turns the bearing" >:: aims_at_the_offset;
           "near the aim the bearing holds" >:: holds_bearing_near_the_aim;
           "from 105 deg the icon's centre misses the doors"
           >:: icon_centre_misses_the_doors;
           "from 105 deg the aim at the doors enters"
           >:: aimed_at_the_doors_enters;
           "bearing 90 is the stick right" >:: stick_angles;
         ])
