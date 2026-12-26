(* Sv_walk.Counted_tilt: how far down the camera looks, from the sticks sent
   alone. How fast a push tilts is Sv_nav.Camera_pushes' to say. *)
open OUnit2
open Matchers
module Counted = Sv_walk.Counted_tilt
module Sent = Sv_walk.Sent_sticks
module Walk = Sv_rules.Walk_args

let move ?(up = 0.) hold_ms : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., up);
    hold_ms;
    jump = false;
    dash = false;
  }

let batch ?(from_ms = 0.) moves sent =
  Sent.add sent { asked_ms = from_ms; from_ms; moves; turned = false }

let start = Counted.(start ~tilt:usual ~t_ms:0.)

let looks ?(from = start) sent ~to_ms =
  Counted.(tilt (counted from sent ~to_ms))

let degrees want = float_equal ~epsilon:0.5 want
let less = lt (module Float_ord)
let more = gt (module Float_ord)

let stays_with_no_push _ =
  let sent = batch [ move 9_000 ] Sent.none in
  assert_that (looks sent ~to_ms:8_000.) (degrees Counted.usual)

let up_and_down _ =
  let pushed up = batch [ move 500; move ~up 200; move 5_000 ] Sent.none in
  assert_that (looks (pushed 1.) ~to_ms:500.) (degrees Counted.usual);
  assert_that (looks (pushed 1.) ~to_ms:2_000.) (less (Counted.usual -. 5.));
  assert_that (looks (pushed (-1.)) ~to_ms:2_000.) (more (Counted.usual +. 5.))

(* The opening of a plan that lowers the camera. *)
let lowered_from_anywhere _ =
  let opening = [ move ~up:(-1.) 1_500; move ~up:1. 180; move 5_000 ] in
  let sent = batch opening Sent.none in
  let after tilt =
    let from = Counted.start ~tilt ~t_ms:0. in
    let down = Counted.counted from sent ~to_ms:1_500. in
    looks ~from:down sent ~to_ms:3_000.
  in
  assert_that (after 15.) (float_equal ~epsilon:2. Counted.lowered);
  assert_that (after 40.) (float_equal ~epsilon:2. Counted.lowered)

(* A push is counted once, however many pictures come and though the batch it
   went out in is long forgotten. *)
let picture_by_picture _ =
  let sent = batch [ move ~up:0.35 400; move 60_000 ] Sent.none in
  let on (t, sent) i =
    let at = 100. *. float_of_int i in
    let sent = batch ~from_ms:at [ move 1_000 ] sent in
    (Counted.counted t sent ~to_ms:at, sent)
  in
  let until_pushed = Counted.counted start sent ~to_ms:500. in
  let after, _ =
    List.fold_left on (until_pushed, sent) (List.init 95 (fun i -> i + 5))
  in
  assert_that (Counted.tilt after)
    (float_equal ~epsilon:0.01 (Counted.tilt until_pushed));
  assert_that (Counted.tilt after) (less (Counted.usual -. 1.))

let an_earlier_time_changes_nothing _ =
  let sent = batch [ move ~up:1. 1_000 ] Sent.none in
  let from = Counted.start ~tilt:20. ~t_ms:800. in
  assert_that (looks ~from sent ~to_ms:300.) (float_equal 20.)

let level_after_a_battle _ =
  let sent = batch [ move ~up:(-1.) 1_000 ] Sent.none in
  let from = Counted.after_battle ~t_ms:2_000. in
  assert_that (looks ~from sent ~to_ms:3_000.) (degrees 15.)

let () =
  run_test_tt_main
    ("Sv_walk.Counted_tilt"
    >::: [
           "stays with no push" >:: stays_with_no_push;
           "up and down" >:: up_and_down;
           "lowered from anywhere" >:: lowered_from_anywhere;
           "picture by picture" >:: picture_by_picture;
           "an earlier time changes nothing" >:: an_earlier_time_changes_nothing;
           "level after a battle" >:: level_after_a_battle;
         ])
