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
    ?(after_hold = fun _ -> Sv_actions.Walk_interrupt.Continue)
    ?(map_reads = true) r : Aim.game_steps =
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

type interrupt = Sv_actions.Walk_interrupt.t =
  | Continue
  | Talk_started
  | Battle_started
  | Battle_over
[@@deriving show]

(* A hold is whole ms, so the fake's ride ends within half a map px of the
   distance a test names. *)
let near v = float_equal ~epsilon:0.5 v

let at_point x y : Leg.point matcher =
  all_of
    [
      field (fun (p : Leg.point) -> p.x) (near x);
      field (fun (p : Leg.point) -> p.y) (near y);
    ]

type result = (Aim.outcome, Engine_run.Failure.cause) Result.t

let arrived_at x y : result matcher =
  is_ok_and_holds
    (matching ~msg:"Arrived"
       (function Aim.Arrived p -> Some p | Cut _ -> None)
       (at_point x y))

(* One fact of a cut ride: where, on what, or after how many tries. *)
let cut_at x y : result matcher =
  is_ok_and_holds
    (matching ~msg:"Cut"
       (function Aim.Cut { at; _ } -> Some at | Arrived _ -> None)
       (at_point x y))

let cut_by interrupt : result matcher =
  is_ok_and_holds
    (matching ~msg:"Cut"
       (function
         | Aim.Cut { interrupt; _ } -> Some interrupt | Arrived _ -> None)
       (equal_to ~printer:show_interrupt interrupt))

let cut_after tries : result matcher =
  is_ok_and_holds
    (matching ~msg:"Cut"
       (function Aim.Cut { tries; _ } -> Some tries | Arrived _ -> None)
       (equal_to ~printer:string_of_int tries))

let fails_with code : ('a, Engine_run.Failure.cause) Result.t matcher =
  is_error_and_holds
    (field
       (fun (c : Engine_run.Failure.cause) -> c.code)
       (equal_to ~printer:Fun.id code))

(* One hold of the fake: the camera's heading and the px asked. *)
let hold ~heading ~px : (float * float) matcher = pair (near heading) (near px)
let holds r = List.rev r.holds

let rode ?(from = (0., 0.)) ?(tries = 0) steps leg : result =
  Aim.ride steps physics leg ~from:{ x = fst from; y = snd from } ~tries

let test_arrives_first_try _ =
  let r = ride_at 0. 0. in
  assert_that (rode (fake_game_steps r) (ridge ())) (arrived_at 60. 0.);
  assert_that (holds r) (elements_are [ hold ~heading:90. ~px:60. ]);
  assert_that r.map_checks (equal_to ~printer:string_of_int 1)

(* The first hold covers half its distance: the read 30 px off the pin is
   where the second hold aims from. *)
let test_read_off_the_pin_aims_again _ =
  let r = ride_at 0. 0. in
  let covered n = if n = 1 then 0.5 else 1. in
  assert_that (rode (fake_game_steps ~covered r) (ridge ())) (arrived_at 60. 0.);
  assert_that (holds r)
    (elements_are [ hold ~heading:90. ~px:60.; hold ~heading:90. ~px:30. ]);
  assert_that r.map_checks (equal_to ~printer:string_of_int 2)

(* A read 11.4 px from the pin arrives. *)
let test_read_within_the_radius_arrives _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 0.81) r) (ridge ()))
    (arrived_at 48.6 0.)

(* The point's own radius, when wider, takes a read farther off (24 px). *)
let test_read_within_a_wider_radius_arrives _ =
  let r = ride_at 0. 0. in
  let wide = ridge () in
  let wide = { wide with point = { wide.point with stop_radius = 25. } } in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 0.6) r) wide)
    (arrived_at 36. 0.)

(* Held against a rock from 30 px east of the last point: the read has not
   moved, so the ride backs 20 px toward that point and aims again. *)
let test_stuck_ride_backs_off _ =
  let r = ride_at 30. 0. in
  let covered n = if n = 1 then 0. else 1. in
  assert_that
    (rode ~from:(30., 0.) (fake_game_steps ~covered r) (ridge ()))
    (arrived_at 60. 0.);
  assert_that (holds r)
    (elements_are
       [
         hold ~heading:90. ~px:30.;
         hold ~heading:270. ~px:20.;
         hold ~heading:90. ~px:50.;
       ])

(* A ride less than 20 px from the last point backs only as far as it. *)
let test_back_off_stops_at_the_last_point _ =
  let r = ride_at 8. 0. in
  let covered n = if n = 1 then 0. else 1. in
  assert_that
    (rode ~from:(8., 0.) (fake_game_steps ~covered r) (ridge ()))
    (arrived_at 60. 0.);
  assert_that (holds r)
    (elements_are
       [
         hold ~heading:90. ~px:52.;
         hold ~heading:270. ~px:8.;
         hold ~heading:90. ~px:60.;
       ])

(* A ride that covers nearly twice each hold lands past the pin, then short
   of it, and so on: the first hold and 16 more, then the leg fails. *)
let test_never_within_reach_fails _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 1.95) r) (ridge ()))
    (fails_with "aim_not_reached");
  assert_that r.holds (size_is (1 + Aim.max_tries));
  assert_that Aim.max_tries (equal_to ~printer:string_of_int 16)

(* Tries spent before (a wild battle on the leg) count: a miss on the last
   one fails with no hold more. *)
let test_tries_spent_before_count _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode ~tries:Aim.max_tries
       (fake_game_steps ~covered:(fun _ -> 1.95) r)
       (ridge ()))
    (fails_with "aim_not_reached");
  assert_that r.holds (size_is 1)

let test_no_confirm_opens_no_map _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~covered:(fun _ -> 0.5) r) (ridge ~confirm:false ()))
    (arrived_at 60. 0.);
  assert_that r.map_checks (equal_to ~printer:string_of_int 0)

(* The map does not read: a point on the way is taken at the hold's reckoned
   end after the leg's two checks. *)
let test_unread_confirm_on_the_way _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~map_reads:false r) (ridge ()))
    (arrived_at 60. 0.);
  assert_that r.map_checks (equal_to ~printer:string_of_int 2)

(* The map does not read at the route's end: the leg fails. *)
let test_unread_confirm_at_the_end _ =
  let r = ride_at 0. 0. in
  assert_that
    (rode (fake_game_steps ~map_reads:false r) (ridge ~last:true ()))
    (fails_with "aim_end_unread")

(* A hold the overworld cut at half ends the ride at its reckoned end, the
   tries kept. *)
let test_cut_hold_is_handed_back _ =
  let r = ride_at 0. 0. in
  let steps =
    fake_game_steps ~held:(fun _ -> 0.5) ~after_hold:(fun _ -> Battle_over) r
  in
  let outcome = rode ~tries:3 steps (ridge ()) in
  assert_that outcome (cut_at 30. 0.);
  assert_that outcome (cut_by Battle_over);
  assert_that outcome (cut_after 3)

(* A battle that shows after a full hold ends the ride before any map
   check. *)
let test_battle_after_a_hold_cuts _ =
  let r = ride_at 0. 0. in
  let steps =
    fake_game_steps
      ~after_hold:(fun _ -> Sv_actions.Walk_interrupt.Battle_over)
      r
  in
  let outcome = rode steps (ridge ()) in
  assert_that outcome (cut_at 60. 0.);
  assert_that outcome (cut_by Battle_over);
  assert_that outcome (cut_after 0);
  assert_that r.map_checks (equal_to ~printer:string_of_int 0)

let cut_end : Leg.point = { x = 30.; y = 0. }

(* After a battle the map is read along the leg. *)
let test_after_battle_reads_the_map _ =
  let r = ride_at 40. 5. in
  assert_that
    (Aim.after_battle (fake_game_steps r) (ridge ()) ~at:cut_end)
    (is_ok_and_holds (at_point 40. 5.))

(* When the map does not read, the cut hold's reckoned end stands. *)
let test_after_battle_unread_keeps_the_cut_end _ =
  let r = ride_at 40. 5. in
  assert_that
    (Aim.after_battle
       (fake_game_steps ~map_reads:false r)
       (ridge ()) ~at:cut_end)
    (is_ok_and_holds (at_point 30. 0.))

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
           "a read within a wider radius arrives"
           >:: test_read_within_a_wider_radius_arrives;
           "a stuck ride backs off 20 px" >:: test_stuck_ride_backs_off;
           "a back-off stops at the last point"
           >:: test_back_off_stops_at_the_last_point;
           "a pin never within reach fails aim_not_reached"
           >:: test_never_within_reach_fails;
           "tries spent before count" >:: test_tries_spent_before_count;
           "no confirm opens no map" >:: test_no_confirm_opens_no_map;
           "an unread confirm on the way stands"
           >:: test_unread_confirm_on_the_way;
           "an unread confirm at the end fails aim_end_unread"
           >:: test_unread_confirm_at_the_end;
           "a cut hold is handed back" >:: test_cut_hold_is_handed_back;
           "a battle after a hold cuts the ride"
           >:: test_battle_after_a_hold_cuts;
           "after a battle the map is read" >:: test_after_battle_reads_the_map;
           "after a battle an unread map keeps the cut end"
           >:: test_after_battle_unread_keeps_the_cut_end;
         ])
