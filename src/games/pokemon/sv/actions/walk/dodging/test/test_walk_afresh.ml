(* Sv_dodging.Walk_afresh: what a walk knows and forgets where it sets out
   anew. It ran ahead for two seconds, then along a bend to the right, and is
   stopped at three. *)
open OUnit2
open Matchers
open Made_up_walk
open Known_after_a_run
module Afresh = Sv_dodging.Walk_afresh
module Walk = Sv_dodging.Dodge_walk
module Batch_turn = Sv_dodging.Batch_turn
module Stretch = Sv_dodging.Stretch_progress
module Stands = Sv_dodging.Walk_stands
module Ground = Sv_dodging.Dodge_ground
module Wall = Sv_avoid.Wall_turn
module Pose = Sv_motion.Walk_pose

let near v = float_equal ~epsilon:0.02 v
let about v = float_equal ~epsilon:150. v
let is want = equal_to ~printer:string_of_bool want
let count want = equal_to ~printer:string_of_int want
let bend = ahead ~camera:(0.5, 0.) 1_000
let moves = [ ahead 2_000; bend; ahead 3_000; bend ]
let estimate = sent ~from_ms:0. moves standing
let now = 3_000.
let stopped = Estimate.at estimate ~t_ms:now

(* {1 The walk before} *)

let known_ground = (7., -2.)

let way =
  Made_up_source.source ~ground:[ known_ground ]
    ~camera:Sv_dodging.Way_source.camera_left_alone (fun _ -> Nothing_new)
  |> Sv_dodging.Next_way.make

let walled ~left =
  Made_up_ground.reading ~left_hazard:left ~right_hazard:(not left) 0.9 0.9 0.9
  |> Ground.seen Ground.start

(* It dodges, turns from a rock and has had a battle. Its sticks were sent anew
   at 2 s, 5 s of its moves to come. *)
let before : Walk.state =
  let parts, _ = Stands.runs_then_stands moves in
  let stretch = Stretch.start parts ~ends_facing:50. in
  {
    known = off 0.5 (after_two_seconds ~side:(-0.2) ());
    ground = walled ~left:true;
    wall = Made_up_state.from_a_rock;
    turn =
      Batch_turn.turned (Batch_turn.wants Batch_turn.start 30.) ~at_ms:2_500.;
    stretch = Stretch.batch_begins stretch ~hold_ms:5_000;
    way = Some way;
    battles = 1;
  }

let batch : Walk.batch =
  {
    began_ms = 2_000.;
    moves;
    sent = List.tl moves;
    hold_ms = 5_000;
    plan_before = before.known.plan;
    ground_before = walled ~left:false;
  }

let the_walk_before _ =
  assert_that (Planned.dodging before.known.plan) (is true);
  assert_that (Wall.turning before.wall) (is true);
  assert_that before.turn.off_its_way (is true)

(* {1 After it} *)

let other_parts, other_moves = Stands.runs_then_stands [ ahead 5_000 ]

let other =
  Sv_dodging.Way_taken.from_here estimate ~now ~camera:As_it_is other_moves

let first = Afresh.first estimate ~way:(Some way) other_parts other ~now
let calm = Afresh.calm estimate batch before ~now ~left:4_000
let after_battle = Afresh.after_battle estimate batch before ~now ~left:4_000
let after_flee = Afresh.after_flee estimate other_parts other before ~now
let all = [ first; calm; after_battle; after_flee ]
let line (walk : Walk.state) = walk.known.walk
let of_all check = List.iter check all

let from_where_the_player_is _ =
  assert_that stopped.heading (gt (module Float_ord) 20.);
  of_all (fun walk ->
      let pose = Line.pose (line walk) in
      assert_that (Pose.at pose) (pair (near stopped.y) (near stopped.x));
      assert_that (Pose.camera pose) (near stopped.heading);
      assert_that (Line.off_line (line walk)) (near 0.);
      assert_that (Line.held (line walk)) (near 0.);
      assert_that walk.known.at_ms (near now))

(* The stretch's line lies elsewhere: straight on from the plane's origin. *)
let beside_a_line_from_elsewhere _ =
  let elsewhere =
    { other with line = Sv_motion.Recorded_path.straight ~length:5. }
  in
  assert_that stopped.x (gt (module Float_ord) 0.1);
  List.iter
    (fun walk ->
      let pose = Line.pose (line walk) in
      assert_that (Pose.at pose) (pair (near stopped.y) (near stopped.x));
      assert_that (Pose.camera pose) (near stopped.heading);
      assert_that (Line.off_line (line walk)) (near stopped.x))
    [
      Afresh.first estimate ~way:None other_parts elsewhere ~now;
      Afresh.after_flee estimate other_parts elsewhere before ~now;
    ]

(* 3 s ahead from here, then 1 s of the bend; or 5 s ahead. *)
let along_what_is_left _ =
  let left walk = Line.to_end_ms (line walk) in
  List.iter
    (fun walk ->
      assert_that (left walk) (about 3_900.);
      assert_that walk.Walk.stretch.ends_facing (near (2. *. stopped.heading)))
    [ calm; after_battle ];
  List.iter
    (fun walk ->
      assert_that (left walk) (about 4_900.);
      assert_that walk.Walk.stretch.ends_facing (near stopped.heading))
    [ first; after_flee ]

let believed (walk : Walk.state) =
  Planned.believed walk.known.plan ~walk:(line walk)

let nothing_is_seen_or_dodged _ =
  assert_that (believed before) (not_ is_empty);
  of_all (fun walk ->
      assert_that (believed walk) is_empty;
      assert_that (Planned.dodging walk.known.plan) (is false);
      assert_that (Wall.turning walk.wall) (is false);
      assert_that walk.known.ground
        (elements_are [ pair (near 7.) (near (-2.)) ]))

let with_the_estimates_delays _ =
  let estimate =
    Estimate.start slow (Estimate.motion standing) ~tilt:Estimate.lowered_tilt
      stopped
  in
  let walk = Afresh.first estimate ~way:None other_parts other ~now in
  assert_that (walk.known.plan = Planned.start slow) (is true)

let no_ground_known_without_a_way _ =
  let walk = Afresh.first estimate ~way:None other_parts other ~now in
  assert_that walk.known.ground is_empty

let on_its_own_way _ =
  of_all (fun walk ->
      assert_that walk.turn.deg (near 0.);
      assert_that walk.turn.want (near 0.);
      assert_that walk.turn.off_its_way (is false);
      assert_that walk.turn.asked_ms is_none)

let the_next_turn_waits_from _ =
  let since (walk : Walk.state) = walk.turn.since_ms in
  assert_that (since first) (equal_to neg_infinity);
  assert_that (since calm) (near 2_500.);
  assert_that (since after_battle) (near now);
  assert_that (since after_flee) (near now)

(* What a turn to the right comes to by the ground: none towards a wall. *)
let right_by_the_ground (walk : Walk.state) =
  Ground.turn walk.ground walk.known ~began_ms:0. ~t_ms:now ~want:30.

let left_by_the_ground (walk : Walk.state) =
  Ground.turn walk.ground walk.known ~began_ms:0. ~t_ms:now ~want:(-30.)

let the_ground_beside_it _ =
  assert_that (right_by_the_ground calm) (near 0.);
  assert_that (left_by_the_ground calm) (near (-30.));
  List.iter
    (fun walk ->
      assert_that (right_by_the_ground walk) (near 30.);
      assert_that (left_by_the_ground walk) (near (-30.)))
    [ first; after_battle; after_flee ]

let how_far_along_it_is _ =
  let stretch (walk : Walk.state) = walk.stretch in
  List.iter
    (fun walk ->
      assert_that (stretch walk).parts.runs_ms (count 7_000);
      assert_that (stretch walk).played_ms (count 2_000))
    [ calm; after_battle ];
  List.iter
    (fun walk ->
      assert_that (stretch walk).parts.runs_ms (count 5_000);
      assert_that (stretch walk).played_ms (count 0);
      assert_that (stretch walk).tail (is false);
      assert_that (stretch walk).tail_left (count Stretch.max_tail_ms))
    [ first; after_flee ]

(* Its moves are over; a second of the run past them is taken. *)
let past_its_end =
  let stretch = Stretch.into_tail before.stretch ~ms:1_000 in
  { before with stretch = Stretch.batch_begins stretch ~hold_ms:1_000 }

let the_run_past_its_end_is_kept _ =
  List.iter
    (fun (walk : Walk.state) ->
      assert_that walk.stretch.tail (is true);
      assert_that walk.stretch.tail_left (count 3_000);
      assert_that (Line.to_end_ms (line walk)) (about 0.))
    [
      Afresh.calm estimate batch past_its_end ~now ~left:0;
      Afresh.after_battle estimate batch past_its_end ~now ~left:0;
    ];
  let fled = Afresh.after_flee estimate other_parts other past_its_end ~now in
  assert_that fled.stretch.tail (is false);
  assert_that fled.stretch.tail_left (count Stretch.max_tail_ms)

let battles_are_counted _ =
  let battles (walk : Walk.state) = walk.battles in
  assert_that (List.map battles all)
    (elements_are [ count 0; count 1; count 2; count 2 ])

let the_way_is_kept _ =
  of_all (fun walk -> assert_that (Option.is_some walk.way) (is true))

let suite =
  "walk afresh"
  >::: [
         "the walk before" >:: the_walk_before;
         "from where the player is" >:: from_where_the_player_is;
         "beside a line from elsewhere" >:: beside_a_line_from_elsewhere;
         "with the estimate's delays" >:: with_the_estimates_delays;
         "along what is left" >:: along_what_is_left;
         "nothing is seen or dodged" >:: nothing_is_seen_or_dodged;
         "no ground known without a way" >:: no_ground_known_without_a_way;
         "on its own way" >:: on_its_own_way;
         "the next turn waits from" >:: the_next_turn_waits_from;
         "the ground beside it" >:: the_ground_beside_it;
         "how far along it is" >:: how_far_along_it_is;
         "the run past its end is kept" >:: the_run_past_its_end_is_kept;
         "battles are counted" >:: battles_are_counted;
         "the way is kept" >:: the_way_is_kept;
       ]

let () = run_test_tt_main suite
