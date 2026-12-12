(* Sv_walk.Aim_leg on a fake ride: a player that moves along the camera's
   heading at the ride's speed, by the share of each hold the test gives, and
   a map check that reads where the player stands. *)

open OUnit2
open Matchers
module Leg = Stick_walk.Map_leg
module MW = Sv_walk.Map_walk
module Aim = Sv_walk.Aim_leg

let physics = MW.ride_physics

type ride = {
  mutable at : Leg.point;
  mutable heading : float;
  mutable holds : (float * float) list;  (** heading, px asked; newest first *)
  mutable map_checks : int;
  mutable log : string list;
}

let rad deg = deg *. Float.pi /. 180.

(* [covered n]: the share of hold [n]'s distance the ride covers (1: all of
   it; 0: held against a rock). [held n]: the share of hold [n] held before
   the overworld went. [map_reads]: whether the map check reads. *)
let fake_game_steps ?(covered = fun _ -> 1.) ?(held = fun _ -> 1.)
    ?(after_hold = fun _ -> MW.Continue) ?(map_reads = true) r : Aim.game_steps
    =
  let hold_forward ~hold_ms =
    let n = List.length r.holds + 1 in
    let px = physics.speed *. float_of_int hold_ms /. 1000. in
    let d = px *. covered n *. held n in
    r.holds <- (r.heading, Float.round px) :: r.holds;
    r.at <-
      {
        x = r.at.x +. (d *. Float.sin (rad r.heading));
        y = r.at.y -. (d *. Float.cos (rad r.heading));
      };
    int_of_float (float_of_int hold_ms *. held n)
  in
  let read_on_map ~around:((hint : Leg.point), radius) =
    r.map_checks <- r.map_checks + 1;
    if map_reads && Float.hypot (r.at.x -. hint.x) (r.at.y -. hint.y) <= radius
    then Ok r.at
    else Error (Engine_run.Failure.cause "map_position_not_read" "none")
  in
  {
    face =
      (fun ~heading_deg ->
        r.heading <- heading_deg;
        Ok ());
    hold_forward;
    check_interrupt = (fun () -> Ok (after_hold (List.length r.holds)));
    reads =
      {
        read_position = (fun ~last:_ -> Ok None);
        read_on_map;
        wait_ms = ignore;
        log = (fun line -> r.log <- line :: r.log);
      };
  }

let ride_at x y =
  { at = { x; y }; heading = 0.; holds = []; map_checks = 0; log = [] }

(* The ridge 60 px east of the last point, a confirm on the way. *)
let ridge ?(confirm = true) ?(last = false) () : Aim.leg =
  {
    walk = "test";
    point = { name = "ridge"; pin = { x = 60.; y = 0. }; stop_radius = 0. };
    prev = { x = 0.; y = 0. };
    confirm;
    last;
  }

(* A whole map px, north of the start never "-0". *)
let px v = Float.round v +. 0.

(* An outcome in whole map px, or the failure's code. *)
let outcome_text = function
  | Ok (Aim.Arrived p) ->
      Printf.sprintf "arrived (%.0f, %.0f)" (px p.x) (px p.y)
  | Ok (Cut { at; interrupt; tries }) ->
      Printf.sprintf "cut (%.0f, %.0f) %s after %d" (px at.x) (px at.y)
        (match interrupt with
        | MW.Continue -> "continue"
        | Talk_started -> "talk"
        | Battle_started -> "battle"
        | Battle_over -> "battle over")
        tries
  | Error (c : Engine_run.Failure.cause) -> c.code

let holds_text r =
  List.rev_map (fun (h, px) -> Printf.sprintf "%.0f:%.0f" h px) r.holds
  |> String.concat " "

let rode ?(from = (0., 0.)) ?(tries = 0) steps leg =
  Aim.ride steps physics leg ~from:{ x = fst from; y = snd from } ~tries
  |> outcome_text

let test_arrives_first_try _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that (holds_text r) (equal_to ~printer:Fun.id "90:60");
  assert_that r.map_checks (equal_to ~printer:string_of_int 1)

(* The first hold covers half its distance: the read 30 px off the pin is
   where the second hold aims from. *)
let test_read_off_the_pin_aims_again _ =
  let r = ride_at 0. 0. in
  let covered n = if n = 1 then 0.5 else 1. in
  assert_that
    (rode (fake_game_steps ~covered r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that (holds_text r) (equal_to ~printer:Fun.id "90:60 90:30");
  assert_that r.map_checks (equal_to ~printer:string_of_int 2)

(* A read 12 px from the pin arrives; the point's own radius, when wider,
   takes a read farther off. *)
let test_read_within_the_radius_arrives _ =
  let covered _ = 0.81 in
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (49, 0)");
  let r = ride_at 0. 0. in
  let wide = ridge () in
  let wide = { wide with point = { wide.point with stop_radius = 25. } } in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 0.6) r) wide)
    (equal_to ~printer:Fun.id "arrived (36, 0)")

(* Held against a rock from 30 px east of the last point: the read has not
   moved, so the ride backs 20 px toward that point and aims again. *)
let test_stuck_ride_backs_off _ =
  let r = ride_at 30. 0. in
  let covered n = if n = 1 then 0. else 1. in
  assert_that
    (rode ~from:(30., 0.) (fake_game_steps ~covered r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that (holds_text r) (equal_to ~printer:Fun.id "90:30 270:20 90:50")

(* A ride less than 20 px from the last point backs only as far as it. *)
let test_back_off_stops_at_the_last_point _ =
  let r = ride_at 8. 0. in
  let covered n = if n = 1 then 0. else 1. in
  assert_that
    (rode ~from:(8., 0.) (fake_game_steps ~covered r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that (holds_text r) (equal_to ~printer:Fun.id "90:52 270:8 90:60")

(* A ride that covers nearly twice each hold lands past the pin, then short
   of it, and so on: the first hold and 16 more, then the leg fails. *)
let test_never_within_reach_fails _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 1.95) r) (ridge ()))
    (equal_to ~printer:Fun.id "aim_not_reached");
  assert_that (List.length r.holds)
    (equal_to ~printer:string_of_int (1 + Aim.max_tries));
  assert_that Aim.max_tries (equal_to ~printer:string_of_int 16)

(* Tries spent before (a wild battle on the leg) count: a miss on the last
   one fails with no hold more. *)
let test_tries_spent_before_count _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode ~tries:Aim.max_tries
       (fake_game_steps ~covered:(fun _ -> 1.95) r)
       (ridge ()))
    (equal_to ~printer:Fun.id "aim_not_reached");
  assert_that (List.length r.holds) (equal_to ~printer:string_of_int 1)

let test_no_confirm_opens_no_map _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 0.5) r) (ridge ~confirm:false ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that r.map_checks (equal_to ~printer:string_of_int 0)

(* The map does not read: a point on the way is taken at the hold's reckoned
   end after the leg's two checks; the route's end fails. *)
let test_unread_confirm _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~map_reads:false r) (ridge ()))
    (equal_to ~printer:Fun.id "arrived (60, 0)");
  assert_that r.map_checks (equal_to ~printer:string_of_int 2);
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~map_reads:false r) (ridge ~last:true ()))
    (equal_to ~printer:Fun.id "aim_end_unread")

(* A hold the overworld cut at half, and a battle that shows after a full
   hold: both end the ride before any map check, the tries kept. *)
let test_cut_hold_is_handed_back _ =
  let r = ride_at 0. 0. in
  let steps =
    fake_game_steps ~held:(fun _ -> 0.5) ~after_hold:(fun _ -> Battle_over) r
  in
  assert_that
    (rode ~tries:3 steps (ridge ()))
    (equal_to ~printer:Fun.id "cut (30, 0) battle over after 3");
  let r = ride_at 0. 0. in
  let steps = fake_game_steps ~after_hold:(fun _ -> MW.Battle_over) r in
  assert_that
    (rode steps (ridge ()))
    (equal_to ~printer:Fun.id "cut (60, 0) battle over after 0");
  assert_that r.map_checks (equal_to ~printer:string_of_int 0)

let point_text = function
  | Ok (p : Leg.point) -> Printf.sprintf "(%.0f, %.0f)" (px p.x) (px p.y)
  | Error (c : Engine_run.Failure.cause) -> c.code

(* After a battle the map is read along the leg; when it does not read, the
   cut hold's reckoned end stands. *)
let test_after_battle_reads_the_map _ =
  let r = ride_at 40. 5. in
  let at : Leg.point = { x = 30.; y = 0. } in
  assert_that
    (Aim.after_battle (fake_game_steps r) (ridge ()) ~at |> point_text)
    (equal_to ~printer:Fun.id "(40, 5)");
  assert_that
    (Aim.after_battle (fake_game_steps ~map_reads:false r) (ridge ()) ~at
    |> point_text)
    (equal_to ~printer:Fun.id "(30, 0)")

let () =
  run_test_tt_main
    ("aim_leg"
    >::: [
           "a hold that reaches the pin arrives at its read"
           >:: test_arrives_first_try;
           "a read off the pin is aimed at again"
           >:: test_read_off_the_pin_aims_again;
           "a read within the radius arrives"
           >:: test_read_within_the_radius_arrives;
           "a stuck ride backs off 20 px" >:: test_stuck_ride_backs_off;
           "a back-off stops at the last point"
           >:: test_back_off_stops_at_the_last_point;
           "a pin never within reach fails aim_not_reached"
           >:: test_never_within_reach_fails;
           "tries spent before count" >:: test_tries_spent_before_count;
           "no confirm opens no map" >:: test_no_confirm_opens_no_map;
           "an unread confirm stands on the way, fails at the end"
           >:: test_unread_confirm;
           "a cut hold is handed back" >:: test_cut_hold_is_handed_back;
           "after a battle the map is read" >:: test_after_battle_reads_the_map;
         ])
