(* Which places read on a walk are believed (Sv_place.Place_belief): made-up
   places for each rule, then three walks on the sticks our own console runs
   sent. area_zero_beliefs.json holds those sticks and the times of the pictures
   that showed a place; the places, and when they were read, are made up. What
   the Python tool that steered them makes of each must be the same here. *)
open OUnit2
open Matchers
module Belief = Sv_place.Place_belief
module Args = Sv_rules.Walk_args
module Json = Yojson.Safe.Util

type why = Belief.why = As_counted | Held | Count_was_off | Taken
[@@deriving show]

type believed = Belief.believed = { late_ms : float; why : why }
[@@deriving show]

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving show]

(* The belief with the sticks it is asked with. *)
type walk = { sticks : Belief.sticks; belief : Belief.t }

let walk ?error moves =
  let sent =
    Sv_motion.Sent_sticks.(add none { asked_ms = 0.; from_ms = 0.; moves })
  in
  {
    sticks = { motion = Sv_motion.Motion.on_foot; sent };
    belief = Belief.start ?error ~t_ms:0. { x = 0.; y = 0.; heading = 0. };
  }

let due t = Belief.due t.sticks t.belief

let set_down t ~error ~t_ms place =
  { t with belief = Belief.start ~error ~t_ms place }

let look_at t picture =
  let belief, believed = Belief.look t.sticks t.belief picture in
  ({ t with belief }, believed)

let pose x y heading : pose = { x; y; heading }

let move ?(right_stick = (0., 0.)) hold_ms : Args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

(* Runs straight ahead from (0, 0), one a second but for the first .1 s. *)
let running ?error () = walk ?error [ move 60000 ]

let look (t, _) (at_s, place) =
  let taken_ms = 1000. *. at_s in
  look_at t { taken_ms; read_ms = taken_ms +. 500.; place }

let after t looks = List.fold_left look (t, None) looks
let why_of_last (_, believed) = Option.map (fun b -> b.why) believed

(* What the last of these pictures, on a straight run, is believed for. *)
let last ?error looks = why_of_last (after (running ?error ()) looks)
let believed reason = is_some_and (equal_to ~printer:show_why reason)
let ahead y = pose 0. y 0.

let test_where_the_sticks_have_the_player _ =
  assert_that (last [ (1., ahead 1.5) ]) (believed Belief.As_counted);
  assert_that (last [ (1., ahead 1.7) ]) is_none;
  assert_that (last [ (1., pose 0. 1. 5.) ]) (believed Belief.As_counted);
  assert_that (last [ (1., pose 0. 1. 7.) ]) is_none

let test_a_second_that_moved_with_the_sticks _ =
  assert_that
    (last [ (5., ahead 3.); (7., ahead 5.1) ])
    (believed Belief.As_counted);
  assert_that (last [ (5., ahead 3.); (7., ahead 3.) ]) is_none

(* 1 off a count that is known, 3 off a guess; more with a guess that says so. *)
let test_how_far_off_a_second_may_be _ =
  let two first off =
    first @ [ (2., pose off 1.9 0.); (3., pose off 2.9 0.) ]
  in
  let known = [ (1., ahead 0.9) ] in
  assert_that (last (two known 0.9)) (believed Belief.As_counted);
  assert_that (last (two known 1.2)) is_none;
  assert_that (last (two [] 2.9)) (believed Belief.As_counted);
  assert_that (last (two [] 3.2)) is_none;
  assert_that (last ~error:2. (two [] 3.2)) (believed Belief.As_counted);
  assert_that (last ~error:9. (two [] 6.2)) is_none

let held places =
  List.mapi (fun k place -> (4.5 +. (1.4 *. float_of_int k), place)) places

let test_held _ =
  let after_one places = (1., ahead 0.9) :: held places in
  assert_that (last (after_one [ ahead 0.4; ahead 0.5 ])) is_none;
  assert_that
    (last (after_one [ ahead 0.4; ahead 0.5; ahead 0.45 ]))
    (believed Belief.Held);
  let far = ahead (-12.6) in
  assert_that (last (after_one [ far; far; far; far; far ])) is_none;
  let turned = pose 0. 0.4 30. in
  assert_that (last (after_one [ turned; turned; turned; turned ])) is_none

(* Not moved by the sticks until the picture was read, at 7.8 s. *)
let test_held_until_the_picture_is_read _ =
  let t, _ =
    after (running ())
      ((1., ahead 0.9) :: held [ ahead 0.4; ahead 0.5; ahead 0.45 ])
  in
  assert_that (due t ~t_ms:7700.).y (float_equal ~epsilon:0.01 0.45);
  assert_that (due t ~t_ms:8800.).y (float_equal ~epsilon:0.02 1.45)

let test_held_right_after_a_guess _ =
  let there at_s = (at_s, ahead 0.) in
  assert_that
    (last ~error:1.4 [ there 2.; there 3.4; there 4.8 ])
    (believed Belief.Held)

(* 13 behind the count, but moving as it does. *)
let test_the_count_was_off _ =
  let behind at_s = (at_s, ahead (at_s -. 13.)) in
  let known = (1., ahead 0.9) in
  assert_that (last [ known; behind 20.; behind 21.5 ]) is_none;
  assert_that
    (last [ known; behind 20.; behind 21.5; behind 23. ])
    (believed Belief.Count_was_off);
  assert_that (last [ known; behind 20.; behind 21.; behind 22. ]) is_none

(* 13 behind the count, and standing as the sticks have them. *)
let test_the_count_was_off_for_one_who_stands _ =
  let standing = walk [ { (move 60000) with y = 0. } ] in
  let behind at_s = (at_s, ahead (-13.)) in
  let last looks = why_of_last (after standing ((1., ahead 0.) :: looks)) in
  assert_that (last [ behind 20.; behind 24.; behind 27. ]) is_none;
  assert_that
    (last [ behind 20.; behind 24.; behind 28.5 ])
    (believed Belief.Count_was_off)

(* 30 degrees to the right from 1 s on, in 973 ms. *)
let turning = walk [ move 1000; move ~right_stick:(0.35, 0.) 973; move 60000 ]

(* The turn, seen half a second late. *)
let test_a_late_picture_in_a_turn _ =
  let shown = due turning ~t_ms:1400. in
  let t, believed = after turning [ (1.9, shown) ] in
  assert_that
    (Option.map (fun b -> b.late_ms) believed)
    (is_some_and (float_equal ~epsilon:50.1 500.));
  assert_that (due t ~t_ms:4000.).heading (float_equal ~epsilon:3. 30.);
  (* No delay excuses a place that is off, or a heading no turn gives. *)
  assert_that
    (why_of_last (after turning [ (1.9, { shown with x = 3. }) ]))
    is_none;
  assert_that
    (why_of_last (after turning [ (1.9, { shown with heading = -20. }) ]))
    is_none

(* After a picture half a second late, one half a second later is due to show
   where the player is now. *)
let test_where_the_player_is_after_a_late_picture _ =
  let t, _ = after turning [ (1.9, due turning ~t_ms:1400.) ] in
  let far_on = Belief.at t.sticks t.belief ~t_ms:6000.
  and shown = due t ~t_ms:6500. in
  assert_that
    (Sv_rules.Goal_route.distance
       { x = far_on.x; y = far_on.y }
       { x = shown.x; y = shown.y })
    (float_equal ~epsilon:0.06 0.)

(* It is due 1.9 ahead at 2 s, whatever is read then. *)
let test_the_last_verdict _ =
  let last looks =
    Belief.last_verdict (fst (after (running ()) looks)).belief
  in
  assert_that (last []) is_none;
  let verdict place =
    match last [ (2., place) ] with
    | None -> assert_failure "no verdict"
    | Some v -> v
  in
  let right = verdict (ahead 2.2) and wrong = verdict (ahead 5.) in
  assert_that right.picture.taken_ms (float_equal 2000.);
  assert_that right.due.y (float_equal ~epsilon:0.02 1.9);
  assert_that (Option.map (fun b -> b.why) right.believed) (believed As_counted);
  assert_that wrong.due.y (float_equal ~epsilon:0.02 1.9);
  assert_that wrong.believed is_none

let test_set_down _ =
  let t, _ = after (running ()) [ (1., ahead 0.9); (4., ahead 20.) ] in
  let t = set_down t ~error:0.6 ~t_ms:5000. (pose 9. 9. 0.) in
  assert_that (due t ~t_ms:6000.).y (float_equal ~epsilon:0.01 10.);
  (* The place doubted before bears nothing out. *)
  assert_that (why_of_last (after t [ (6., ahead 21.9) ])) is_none

(* Six off the guess, which would be doubted. *)
let test_taken_whatever_the_sticks_say _ =
  let t, _ = after (running ()) [ (1., ahead 0.9) ] in
  let t = set_down t ~error:0.6 ~t_ms:5000. (pose 9. 9. 0.) in
  let picture : Belief.picture =
    { taken_ms = 6000.; read_ms = 6300.; place = pose 9. 3. 0. }
  in
  let t = { t with belief = Belief.take t.sticks t.belief picture } in
  let verdict = Option.get (Belief.last_verdict t.belief) in
  let why = Option.map (fun b -> b.Belief.why) verdict.believed in
  assert_that why (believed Belief.Taken);
  assert_that (due t ~t_ms:7000.).y (float_equal ~epsilon:0.05 4.);
  (* No longer a guess, so a second one 2 off does not bear out the first. *)
  assert_that
    (why_of_last (after t [ (7., pose 11. 4. 0.); (8., pose 11. 5. 0.) ]))
    is_none

(* The recorded walks. *)

let ms json = float_of_int (Json.to_int json)
let list_of field json = Json.to_list (Json.member field json)

let pose_of = function
  | [ x; y; heading ] ->
      Json.(pose (to_number x) (to_number y) (to_number heading))
  | _ -> assert_failure "a place is x, y, heading"

let stick_move json : Args.stick_move =
  match Json.to_list json with
  | [ x; y; right_x; right_y; hold ] ->
      {
        x = Json.to_number x;
        y = Json.to_number y;
        right_stick = Json.(to_number right_x, to_number right_y);
        hold_ms = Json.to_int hold;
        jump = false;
        dash = false;
      }
  | _ -> assert_failure "a move is left x, y, right x, y, ms"

let why_of = function
  | "as counted" -> As_counted
  | "held" -> Held
  | "count was off" -> Count_was_off
  | other -> assert_failure ("no such reason: " ^ other)

let show_made = [%show: believed option]

(* What Python made of it: null, or its reason and the delay. *)
let made_by_python = function
  | [ reason; late ] ->
      Some { late_ms = ms late; why = why_of (Json.to_string reason) }
  | _ -> None

let same_made =
  Option.equal (fun a b ->
      a.why = b.why && Float.abs (a.late_ms -. b.late_ms) <= 0.01)

let same_place (a : pose) (b : pose) =
  Float.abs (a.x -. b.x) <= 0.02
  && Float.abs (a.y -. b.y) <= 0.02
  && Float.abs (Sv_rules.Goal_route.wrap (a.heading -. b.heading)) <= 0.5

(* A picture is when it was taken and read, its place, where Python has it due,
   and Python's reason to believe it with the delay, or null. *)
let picture (t, reasons) json =
  match Json.to_list json with
  | taken :: read :: x :: y :: heading :: due_x :: due_y :: due_heading :: made
    ->
      let taken_ms = ms taken in
      let msg = Printf.sprintf "the picture taken at %.0f ms" taken_ms in
      assert_that (due t ~t_ms:taken_ms)
        (equal_to ~msg ~cmp:same_place ~printer:show_pose
           (pose_of [ due_x; due_y; due_heading ]));
      let place = pose_of [ x; y; heading ] in
      let t, believed = look_at t { taken_ms; read_ms = ms read; place } in
      let wanted = made_by_python made in
      assert_that believed
        (equal_to ~msg ~cmp:same_made ~printer:show_made wanted);
      let reason = Option.map (fun b -> b.why) believed in
      (t, reason :: reasons)
  | _ -> assert_failure "a picture is times, place, place due, reason, delay"

(* A walk goes on from each set-down with the sticks sent before. *)
let run_again json =
  let t = walk (List.map stick_move (list_of "sticks" json)) in
  let part (t, reasons) json =
    let error = Json.to_number (Json.member "error" json) in
    let t_ms = ms (Json.member "from_ms" json) in
    let t = set_down t ~error ~t_ms (pose_of (list_of "place" json)) in
    List.fold_left picture (t, reasons) (list_of "pictures" json)
  in
  snd (List.fold_left part (t, []) (list_of "parts" json))

let count reason = List.fold_left (fun n r -> if r = reason then n + 1 else n) 0

let test_the_recorded_walks _ =
  let recorded = Yojson.Safe.from_file "area_zero_beliefs.json" in
  let reasons = List.concat_map run_again (list_of "walks" recorded) in
  assert_that
    (List.map
       (fun reason -> count reason reasons)
       [ Some Belief.As_counted; Some Held; Some Count_was_off; None ])
    (elements_are (List.map equal_to [ 182; 1; 1; 29 ]))

let () =
  run_test_tt_main
    ("place_belief"
    >::: [
           "where the sticks have the player"
           >:: test_where_the_sticks_have_the_player;
           "a second that moved with the sticks"
           >:: test_a_second_that_moved_with_the_sticks;
           "how far off a second may be" >:: test_how_far_off_a_second_may_be;
           "held" >:: test_held;
           "held until the picture is read"
           >:: test_held_until_the_picture_is_read;
           "held right after a guess" >:: test_held_right_after_a_guess;
           "the count was off" >:: test_the_count_was_off;
           "the count was off for one who stands"
           >:: test_the_count_was_off_for_one_who_stands;
           "a late picture in a turn" >:: test_a_late_picture_in_a_turn;
           "where the player is after a late picture"
           >:: test_where_the_player_is_after_a_late_picture;
           "the last verdict" >:: test_the_last_verdict;
           "set down" >:: test_set_down;
           "taken" >:: test_taken_whatever_the_sticks_say;
           "the recorded walks" >:: test_the_recorded_walks;
         ])
