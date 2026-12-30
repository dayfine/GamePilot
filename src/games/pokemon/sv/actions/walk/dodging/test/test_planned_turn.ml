(* Sv_dodging.Planned_turn: what turn a walk asks for after a frame. The walks
   run along a straight line, up the plane from its origin. *)
open OUnit2
open Matchers
open Made_up_walk
open Known_after_a_run
open Made_up_state
module Turn = Sv_dodging.Planned_turn
module Stretch = Sv_dodging.Stretch_progress
module Stall = Sv_avoid.Visual_stall

let near v = float_equal ~epsilon:0.01 v
let is want = equal_to ~printer:string_of_bool want

(* Its last frame asked for 7 degrees, unless told otherwise. *)
let walking ?(want = 7.) known = Made_up_state.walking ~want known
let asks_for deg = field (fun (walk : Walk.state) -> walk.turn.want) (near deg)

(* {1 The dodge and the walk's own way} *)

let t_ms = 2_400.

let read ?(room = unknown) ?(stick = (0., 1.)) ?(t_ms = t_ms) things walk =
  Turn.read walk ~room ~t_ms ~stick things

let turns_from_one_on_its_way _ =
  let walk = read one_ahead (walking seen_nothing) in
  assert_that walk (asks_for 45.);
  assert_that (Planned.dodging walk.known.plan) (is true)

let no_turn_with_nothing_there _ =
  assert_that (read nothing_seen (walking seen_nothing)) (asks_for 0.)

(* With the stick let go the player looks the camera's way: no dodge there. *)
let none_while_the_stick_rests _ =
  let walk = read ~stick:(0., 0.) one_ahead (walking seen_nothing) in
  assert_that walk (asks_for 0.);
  assert_that (Planned.dodging walk.known.plan) (is false)

(* A "!" straight ahead, over a Pokémon that is seen there or not. *)
let marked under =
  let alert : Sv_avoid.Things_seen.alert = { bearing_deg = 0.; under } in
  { nothing_seen with alert = Some alert }

let from_a_mark_to_the_side_held _ =
  let after deg = read (marked None) (held deg (walking (ran 2_400.))) in
  assert_that (after 30.) (asks_for 45.);
  assert_that (after (-30.)) (asks_for (-45.))

let within_its_room _ =
  let in_room room = read ~room one_ahead (walking seen_nothing) in
  assert_that (in_room (room 3. 0.1)) (asks_for (-30.));
  assert_that (in_room (room 0.1 3.)) (asks_for 45.);
  assert_that (in_room (room 0.1 0.1)) (asks_for 0.)

(* 0.5 s to the right of the line. *)
let back_to_the_line _ =
  assert_that
    (read nothing_seen (walking (ran ~deg:30. 1_100.)))
    (asks_for (-10.))

let around_known_ground_on_the_way_back _ =
  let walk = walking (off 0.5 seen_nothing) in
  assert_that (read nothing_seen walk) (asks_for (-45.))

(* {1 Between looks} *)

let keep room walk = Turn.keep_to_room walk ~room ~t_ms

let a_held_turn_ends_with_the_room _ =
  assert_that (keep unknown dodging) (asks_for 45.);
  assert_that (keep (room 0.1 0.1) dodging) (asks_for 0.)

let off_line = walking (read nothing_seen (walking (ran ~deg:30. 1_100.))).known

let keeps_what_was_asked_with_no_dodge _ =
  assert_that (keep unknown off_line) (asks_for 7.)

let between ?(room = unknown) ?(began_ms = 2_000.) walk =
  Turn.between_looks walk ~began_ms ~room ~t_ms

let the_dodge_goes_on_between_looks _ =
  assert_that (between dodging) (asks_for 45.);
  assert_that (between ~room:(room 0.1 0.1) dodging) (asks_for 0.)

let own_way_only_once_the_sticks_have_started _ =
  assert_that (between off_line) (asks_for (-10.));
  assert_that (between ~began_ms:t_ms off_line) (asks_for (-10.));
  assert_that (between ~began_ms:(t_ms +. 1.) off_line) (asks_for 7.)

(* The way back is to the left, where a wall is: seen before, it still counts. *)
let the_ground_seen_last_holds _ =
  let walled =
    Made_up_ground.reading ~left_hazard:true 0.9 0.9 0.9
    |> Sv_dodging.Dodge_ground.seen Sv_dodging.Dodge_ground.start
  in
  let walk = { off_line with ground = walled } in
  assert_that (between walk) (asks_for 0.);
  assert_that (between ~began_ms:(t_ms +. 1.) walk) (asks_for 7.)

let past_the_room _ =
  let past deg room =
    let asked = { dodging with turn = Batch_turn.wants dodging.turn (-.deg) } in
    Turn.past_room (held deg asked) ~room
  in
  assert_that (past 45. (room 2. 2.)) (is false);
  assert_that (past 45. (room 2. 0.1)) (is true);
  assert_that (past 45. (room 0.1 2.)) (is false);
  assert_that (past (-45.) (room 0.1 2.)) (is true);
  assert_that
    (Turn.past_room
       { dodging with turn = Batch_turn.wants dodging.turn 45. }
       ~room:(room 0.1 0.1))
    (is false)

(* {1 Pressed against a rock} *)

(* Its sticks run 30 degrees off the line since 0. *)
let estimate =
  sent ~from_ms:0. (Sv_dodging.Stick_turns.turned_moves 30. moves) standing

let stands = Made_up_ground.stands

(* The ground read on the left alone, at half a picture a second. *)
let runs : Stall.bands =
  { left = Some { speed_per_s = 0.5; response = 1. }; right = None }

let look ?(estimate = estimate) ?(batch = batch) ?(stick = (0., 1.)) bands walk
    t_ms =
  Turn.from_wall estimate batch walk ~t_ms ~stick bands

(* Pictures 200 ms apart. *)
let rec looks ?estimate ?batch ?stick bands ~from_ms ~to_ms walk =
  if from_ms > to_ms then walk
  else
    look ?estimate ?batch ?stick bands walk (float_of_int from_ms)
    |> looks ?estimate ?batch ?stick bands ~from_ms:(from_ms + 200) ~to_ms

let held_up ?stick walk = looks ?stick stands ~from_ms:1_000 ~to_ms:2_000 walk
let on_its_way = walking (ran ~deg:30. 3_600.)
let turning (walk : Walk.state) = Wall.turning walk.wall

let turns_from_a_rock _ =
  let before = looks stands ~from_ms:1_000 ~to_ms:1_800 on_its_way in
  assert_that before (asks_for 7.);
  let after = held_up on_its_way in
  assert_that after (asks_for 120.);
  assert_that (turning after) (is true)

let held_up_beside_a_wall =
  let source =
    Made_up_source.source ~beside:{ left = None; right = Some Wall }
      ~camera:Sv_dodging.Way_source.camera_left_alone (fun _ -> Nothing_new)
  in
  let way = Some (Sv_dodging.Next_way.make source) in
  held_up { on_its_way with way }

let first_away_from_the_wall_beside_its_way _ =
  assert_that held_up_beside_a_wall (asks_for (-120.))

(* The turn aside is held up for a second too. *)
let back_then_aside_again _ =
  let back = looks stands ~from_ms:2_200 ~to_ms:3_200 held_up_beside_a_wall in
  assert_that back (asks_for 180.);
  let aside = looks runs ~from_ms:3_400 ~to_ms:4_200 back in
  assert_that aside (asks_for (-120.));
  assert_that (turning aside) (is true)

(* From 2 s on the sticks also turn the camera: pictures show it from about
   2.2 s on, [ms] long. The ground read moves with it. *)
let turned_camera ms =
  sent ~from_ms:2_000.
    [ ahead ~camera:(0.35, 0.) ms; ahead 4_000 ]
    (sent ~from_ms:0. moves standing)

let not_ended_by_the_cameras_turn _ =
  let after ?estimate moved_ms =
    looks ?estimate stands ~from_ms:1_600 ~to_ms:(moved_ms - 200) on_its_way
    |> looks ?estimate runs ~from_ms:moved_ms ~to_ms:moved_ms
    |> looks ?estimate stands ~from_ms:(moved_ms + 200) ~to_ms:2_800
    |> turning
  in
  (* 9 degrees, and then 3. *)
  assert_that (after ~estimate:(turned_camera 300) 2_400) (is true);
  assert_that (after ~estimate:(turned_camera 100) 2_400) (is true);
  (* Read between a picture of the turn and one after it. *)
  assert_that (after ~estimate:(turned_camera 300) 2_600) (is true);
  (* Just before the turn is due to show. *)
  assert_that (after ~estimate:(turned_camera 100) 2_100) (is true);
  assert_that (after 2_400) (is false)

(* One 2 s ahead is dodged from 2.4 s on. *)
let not_while_a_dodge_steers _ =
  let held_up = looks stands ~from_ms:2_400 ~to_ms:3_400 in
  let steering = read one_ahead (walking seen_nothing) in
  assert_that (turning (held_up steering)) (is false);
  assert_that (held_up steering) (asks_for 45.);
  let straight_on =
    { steering with turn = Batch_turn.wants steering.turn 0. }
  in
  assert_that (turning (held_up straight_on)) (is true)

(* Held all through the dodge, the ground still on both sides, it turns on the
   first frame after it. *)
let once_the_dodge_is_over _ =
  let stands = { stands with right = stands.left } in
  let dodged =
    read one_ahead (walking seen_nothing)
    |> looks stands ~from_ms:2_400 ~to_ms:3_400
  in
  let straight_on = { dodged with turn = Batch_turn.wants dodged.turn 0. } in
  assert_that (turning dodged) (is false);
  assert_that (turning (look stands straight_on 3_600.)) (is true)

(* A "!" ahead, seen at 2.4 s: the walk runs from it until 3.9 s. *)
let not_while_it_runs_from_one _ =
  let escaping =
    read (marked (Some { ahead = 2.; side = 0. })) (walking seen_nothing)
  in
  assert_that (Planned.dodging escaping.known.plan) (is false);
  let held_up to_ms = looks stands ~from_ms:2_400 ~to_ms escaping in
  assert_that (turning (held_up 3_800)) (is false);
  assert_that (turning (held_up 5_000)) (is true)

let not_while_the_stick_rests _ =
  assert_that (turning (held_up ~stick:(0., 0.1) on_its_way)) (is false);
  assert_that (turning (held_up ~stick:(0.15, 0.15) on_its_way)) (is true)

(* The unturned stick, 30 to the right. *)
let to_the_right = (0.5, sqrt 0.75)

(* As a new stretch that begins with that stick turns the walk's own way. *)
let turned_right (walk : Walk.state) =
  let line = walk.known.walk in
  let path = Sv_motion.Walk_pose.path (Line.pose line) in
  let line = Line.onto line ~stick:to_the_right path in
  { walk with known = Known.with_walk walk.known line }

let the_way_run_stays_with_a_new_stretch _ =
  let after = look runs (turned_right (held_up on_its_way)) 2_200. in
  assert_that after (asks_for 90.);
  assert_that (held_up (turned_right on_its_way)) (asks_for 120.)

(* The turn lasts from 2 s to 3.5 s. *)
let freed ?batch ?stick walk =
  held_up walk |> looks runs ~from_ms:2_200 ~to_ms:3_400 |> fun walk ->
  look ?batch ?stick runs walk 3_600.

let to_end_ms (walk : Walk.state) = Line.to_end_ms walk.known.walk
let off_line_by (walk : Walk.state) = Line.off_line walk.known.walk
let about want = float_equal ~epsilon:5. want

(* 3.5 s of running 30 degrees off the line, then a line from there; of the 10 s
   of moves 6.4 s are left. *)
let goes_on_from_where_it_is _ =
  assert_that (off_line_by (held_up on_its_way)) (near 1.75);
  let walk = freed on_its_way in
  assert_that (turning walk) (is false);
  assert_that walk (asks_for 0.);
  assert_that (off_line_by walk) (near 0.);
  assert_that (to_end_ms walk) (about 6_400.);
  assert_that (Line.to_end walk.known.walk) (near 0.);
  let onwards = look runs { walk with turn = Batch_turn.start } 3_800. in
  assert_that (to_end_ms onwards) (about 6_400.)

(* Turned 60 degrees off it comes on by half as much. *)
let a_turned_batch_has_come_less_far _ =
  let walk = freed (held 60. on_its_way) in
  assert_that (to_end_ms walk) (about 8_200.)

let what_was_played_before_the_batch_counts _ =
  let stretch = Stretch.batch_begins on_its_way.stretch ~hold_ms:8_000 in
  let batch = { batch with began_ms = 2_000. } in
  let walk = freed ~batch { on_its_way with stretch } in
  assert_that (to_end_ms walk) (about 6_400.)

let in_the_run_past_the_end_none_are_left _ =
  let tail = Stretch.into_tail on_its_way.stretch ~ms:2_000 in
  let stretch = Stretch.batch_begins tail ~hold_ms:2_000 in
  let walk = freed { on_its_way with stretch } in
  assert_that (to_end_ms walk) (about 0.)

let restarted (walk : Walk.state) =
  Sv_motion.Walk_pose.restarted (Line.pose walk.known.walk)

(* The line runs where the sticks sent go, and is no new stretch. *)
let along_the_sticks_sent _ =
  let right = Sv_dodging.Stick_turns.turned_moves 30. moves in
  let walk =
    freed ~batch:{ batch with sent = right } ~stick:to_the_right on_its_way
  in
  assert_that (Line.to_end walk.known.walk) (near 30.);
  assert_that (restarted walk) (near 0.)

let no_line_once_all_is_played _ =
  let stretch = Stretch.batch_begins on_its_way.stretch ~hold_ms:0 in
  let walk = freed { on_its_way with stretch } in
  assert_that (to_end_ms walk) (about 0.)

(* A dodge, or a stick let go, ends the turn: the line is new, the turn asked for
   is not the wall's to change. *)
let cut_short_by_something_else _ =
  let walk = held_up on_its_way in
  let one = { nothing_seen with certain = [ { ahead = 2.; side = -0.5 } ] } in
  let dodged = read ~t_ms:2_200. one walk in
  assert_that (Planned.dodging dodged.known.plan) (is true);
  let after = look runs dodged 3_600. in
  assert_that (turning after) (is false);
  assert_that after (asks_for dodged.turn.want);
  assert_that (off_line_by after) (near 0.);
  let let_go = look ~stick:(0., 0.) runs walk 2_200. in
  assert_that (turning let_go) (is false);
  assert_that let_go (asks_for 120.)

let suite =
  "planned turn"
  >::: [
         "turns from one on its way" >:: turns_from_one_on_its_way;
         "no turn with nothing there" >:: no_turn_with_nothing_there;
         "none while the stick rests" >:: none_while_the_stick_rests;
         "from a mark to the side held" >:: from_a_mark_to_the_side_held;
         "within its room" >:: within_its_room;
         "back to the line" >:: back_to_the_line;
         "around known ground on the way back"
         >:: around_known_ground_on_the_way_back;
         "a held turn ends with the room" >:: a_held_turn_ends_with_the_room;
         "keeps what was asked with no dodge"
         >:: keeps_what_was_asked_with_no_dodge;
         "the dodge goes on between looks" >:: the_dodge_goes_on_between_looks;
         "own way only once the sticks have started"
         >:: own_way_only_once_the_sticks_have_started;
         "the ground seen last holds" >:: the_ground_seen_last_holds;
         "past the room" >:: past_the_room;
         "turns from a rock" >:: turns_from_a_rock;
         "first away from the wall beside its way"
         >:: first_away_from_the_wall_beside_its_way;
         "back, then aside again" >:: back_then_aside_again;
         "not ended by the camera's turn" >:: not_ended_by_the_cameras_turn;
         "not while a dodge steers" >:: not_while_a_dodge_steers;
         "once the dodge is over" >:: once_the_dodge_is_over;
         "not while it runs from one" >:: not_while_it_runs_from_one;
         "not while the stick rests" >:: not_while_the_stick_rests;
         "the way run stays with a new stretch"
         >:: the_way_run_stays_with_a_new_stretch;
         "goes on from where it is" >:: goes_on_from_where_it_is;
         "a turned batch has come less far" >:: a_turned_batch_has_come_less_far;
         "what was played before the batch counts"
         >:: what_was_played_before_the_batch_counts;
         "in the run past the end none are left"
         >:: in_the_run_past_the_end_none_are_left;
         "along the sticks sent" >:: along_the_sticks_sent;
         "no line once all is played" >:: no_line_once_all_is_played;
         "cut short by something else" >:: cut_short_by_something_else;
       ]

let () = run_test_tt_main suite
