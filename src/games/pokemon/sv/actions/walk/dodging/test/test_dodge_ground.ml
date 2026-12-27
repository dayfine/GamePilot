(* Sv_dodging.Dodge_ground: the turn the ground beside a walk asks for. *)
open OUnit2
open Matchers
open Known_after_a_run
module Ground = Sv_dodging.Dodge_ground

let near v = float_equal ~epsilon:0.001 v
let is want = equal_to ~printer:string_of_bool want

(* The shares of ground to run on in the three parts of the view. *)
let reading ?(left_hazard = false) ?(right_hazard = false) left center right :
    Sv_avoid.Ground_centering.reading =
  {
    left_walkable = left;
    center_walkable = center;
    right_walkable = right;
    left_hazard;
    right_hazard;
    player_anchor = 1.;
  }

(* Open to the left: the ground alone asks for 10 degrees left. *)
let open_left = reading 0.9 0.2 0.1
let open_right = reading 0.1 0.2 0.9

(* A walk this far to the right of its line; left for a negative one. *)
let off by (known : Known.t) =
  let side = if by < 0. then -1. else 1. in
  let dt_ms = Float.abs by *. 1_000. in
  Line.moved known.walk ~stick:(side, 0.) ~dt_ms ~deg:0.
  |> Known.with_walk known

let nothing = after_seeing nothing_seen
let well_off = off 0.5 nothing
let began_ms = 1_000.
let look ?(ground = Ground.start) r = Ground.seen ground r

(* The walk wants 5 degrees to the right after these looks. *)
let turn_by ?(t_ms = 1_100.) ?(want = 5.) known ground =
  Ground.turn ground known ~began_ms ~t_ms ~want

let turn ?t_ms ?want known r = turn_by ?t_ms ?want known (look r)

let to_the_open_side _ =
  assert_that (turn well_off open_left) (near (-10.));
  assert_that (turn well_off open_right) (near 10.)

let only_well_off_the_line _ =
  assert_that (turn nothing open_left) (near 5.);
  assert_that (turn (off 0.27 nothing) open_left) (near 5.);
  assert_that (turn (off (-0.27) nothing) open_left) (near 5.);
  assert_that (turn (off 0.33 nothing) open_left) (near (-10.));
  assert_that (turn (off (-0.33) nothing) open_left) (near (-10.))

let not_where_the_ground_ahead_is_clear _ =
  assert_that (turn well_off (reading 0.9 0.9 0.1)) (near 5.)

let not_on_even_ground _ =
  assert_that (turn well_off (reading 0.9 0.2 0.9)) (near 5.)

let once_the_sticks_have_started _ =
  assert_that (turn ~t_ms:999. well_off open_left) (near 5.);
  assert_that (turn ~t_ms:1_000. well_off open_left) (near (-10.))

let never_towards_a_wall _ =
  let wall_right = reading ~right_hazard:true 0.9 0.9 0.9 in
  let wall_left = reading ~left_hazard:true 0.9 0.9 0.9 in
  assert_that (turn nothing wall_right) (near 0.);
  assert_that (turn nothing wall_left) (near 5.);
  assert_that (turn ~want:(-5.) nothing wall_left) (near 0.);
  assert_that (turn ~want:(-5.) nothing wall_right) (near (-5.));
  assert_that (turn ~t_ms:999. well_off wall_right) (near 0.)

(* A narrow passage: neither centred nor turned, whichever side is open. *)
let straight_on_between_two_walls _ =
  let between = reading ~left_hazard:true ~right_hazard:true in
  let turned_by want r = turn ~want well_off r in
  assert_that (turned_by 5. (between 0.9 0.2 0.1)) (near 0.);
  assert_that (turned_by (-5.) (between 0.9 0.2 0.1)) (near 0.);
  assert_that (turned_by 5. (between 0.1 0.2 0.9)) (near 0.);
  assert_that (turned_by (-5.) (between 0.1 0.9 0.1)) (near 0.)

(* The open side has a wall: the looks lean to it and give no turn. *)
let not_to_an_open_side_with_a_wall _ =
  let r = reading ~left_hazard:true 0.9 0.2 0.1 in
  let ground = look ~ground:(look open_left) r in
  assert_that (Ground.centres ground well_off) (is true);
  assert_that (turn_by well_off ground) (near 5.);
  assert_that (turn_by ~want:(-10.) well_off ground) (near 0.)

let the_ground_adds_up_over_looks _ =
  let twice = look ~ground:(look open_left) open_left in
  assert_that (turn_by well_off twice) (near (-15.))

let the_last_look_counts _ =
  let ground = look ~ground:(look open_left) (reading 0.9 0.9 0.1) in
  assert_that (turn_by well_off ground) (near 5.)

let without_a_look_the_walk's_own_turn _ =
  assert_that (turn_by well_off Ground.start) (near 5.)

(* {1 While the walk dodges} *)

let dodging = off 0.5 (after_two_seconds ~side:0. ())

(* One with a "!" over it runs at the player. *)
let escaping =
  after_seeing
    {
      nothing_seen with
      alert = Some { bearing_deg = 0.; under = Some { ahead = 2.; side = 0. } };
    }
  |> off 0.5

(* The open side is left, and a wall is on the right. *)
let wall_right = reading ~right_hazard:true 0.9 0.2 0.1

let the_dodge_goes_first _ =
  let t_ms = 2_400. in
  assert_that (Planned.dodging dodging.plan) (is true);
  assert_that (turn ~t_ms dodging wall_right) (near 5.);
  assert_that (Planned.dodging escaping.plan) (is false);
  assert_that (Planned.escaping escaping.plan ~t_ms) (is true);
  assert_that (turn ~t_ms escaping wall_right) (near 5.)

(* The run from a "!" lasts 1.5 s from when it was seen, at 2.4 s. *)
let the_ground_counts_again_after_the_run _ =
  assert_that (turn ~t_ms:3_899. escaping wall_right) (near 5.);
  assert_that (turn ~t_ms:3_901. escaping wall_right) (near (-10.))

(* The plan has looked since the walk went off its line, and dodges nothing. *)
let away_from_the_line_is_no_dodge _ =
  let ground : Planned.ground =
    {
      room = Sv_avoid.Free_way.not_measured;
      rocks = [];
      known = well_off.ground;
    }
  in
  let plan =
    Planned.seen well_off.plan ~ground ~walk:well_off.walk ~t_ms:2_400.
      ~stick:(0., 1.) ~held:0. nothing_seen
  in
  assert_that (Planned.away plan) (is true);
  assert_that (Planned.dodging plan) (is false);
  assert_that
    (turn ~t_ms:2_400. (Known.with_plan well_off plan) open_left)
    (near (-10.))

(* The turn of the dodge led towards the wall: it does not stay. *)
let after_a_dodge_the_ground_seen_in_it_counts _ =
  let ground = look wall_right in
  let t_ms = 2_400. in
  assert_that (turn_by ~t_ms ~want:30. dodging ground) (near 30.);
  assert_that (turn_by ~t_ms ~want:30. well_off ground) (near (-10.));
  assert_that (turn_by ~t_ms ~want:30. nothing ground) (near 0.)

(* {1 Whether it centres} *)

let centres_off_the_line_on_leaning_ground _ =
  let leaning = look open_left in
  assert_that (Ground.centres leaning well_off) (is true);
  assert_that (Ground.centres leaning nothing) (is false);
  assert_that (Ground.centres Ground.start well_off) (is false);
  let even = look (reading 0.9 0.2 0.9) in
  assert_that (Ground.centres even well_off) (is false);
  let walled = look (reading ~right_hazard:true 0.9 0.9 0.9) in
  assert_that (Ground.centres walled well_off) (is true)

let suite =
  "dodge ground"
  >::: [
         "to the open side" >:: to_the_open_side;
         "only well off the line" >:: only_well_off_the_line;
         "not where the ground ahead is clear"
         >:: not_where_the_ground_ahead_is_clear;
         "not on even ground" >:: not_on_even_ground;
         "once the sticks have started" >:: once_the_sticks_have_started;
         "never towards a wall" >:: never_towards_a_wall;
         "straight on between two walls" >:: straight_on_between_two_walls;
         "not to an open side with a wall" >:: not_to_an_open_side_with_a_wall;
         "the ground adds up over looks" >:: the_ground_adds_up_over_looks;
         "the last look counts" >:: the_last_look_counts;
         "without a look" >:: without_a_look_the_walk's_own_turn;
         "the dodge goes first" >:: the_dodge_goes_first;
         "the ground counts again after the run"
         >:: the_ground_counts_again_after_the_run;
         "away from the line is no dodge" >:: away_from_the_line_is_no_dodge;
         "after a dodge" >:: after_a_dodge_the_ground_seen_in_it_counts;
         "centres off the line on leaning ground"
         >:: centres_off_the_line_on_leaning_ground;
       ]

let () = run_test_tt_main suite
