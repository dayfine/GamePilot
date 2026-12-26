(* What was run of the sticks a walk sent (Sv_walk.Sent_sticks), and where it is
   on a stretch worked out before all of them were (Sv_walk.Stretch_start). *)
open OUnit2
open Matchers
module Sent = Sv_walk.Sent_sticks
module Start = Sv_walk.Stretch_start

let near = float_equal ~epsilon:0.001

let starts_at (ahead, right) =
  field (fun (s : Start.t) -> s.at) (pair (near ahead) (near right))

let yaw : Sv_rules.camera_yaw = { standing = 0.1; running = 0.1; dead_ms = 0. }

let hold ?(deg = 0.) ?(camera = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  let x, y = Sv_walk.Pokemon_dodge.turned deg (0., 1.) in
  { x; y; right_stick = (camera, 0.); hold_ms; jump = false; dash = false }

let still hold_ms = { (hold hold_ms) with x = 0.; y = 0. }

let batch ?(turned = false) ?asked_ms ~from_ms moves : Sent.batch =
  let asked_ms = Option.value asked_ms ~default:from_ms in
  { asked_ms; from_ms; moves; turned }

let sent = List.fold_left Sent.add Sent.none
let first = batch ~from_ms:0. [ hold 4_000 ]

(* {1 What was run} *)

let run sent ~from_ms ~to_ms wanted =
  assert_that
    (Sent.between sent ~from_ms ~to_ms)
    (elements_are (List.map equal_to wanted))

let each_until_the_next_began _ =
  let right = batch ~from_ms:1_000. [ hold ~deg:90. 500; hold 2_000 ] in
  let sent = sent [ first; right ] in
  run sent ~from_ms:600. ~to_ms:1_700. [ hold 400; hold ~deg:90. 500; hold 200 ];
  run sent ~from_ms:1_200. ~to_ms:1_300. [ hold ~deg:90. 100 ];
  run sent ~from_ms:200. ~to_ms:300. [ hold 100 ]

let let_go_where_they_ran_out _ =
  let sent =
    sent [ batch ~from_ms:0. [ hold 300 ]; batch ~from_ms:500. [ hold 300 ] ]
  in
  run sent ~from_ms:0. ~to_ms:900. [ hold 300; still 200; hold 300; still 100 ]

let nothing_from_a_battle_on _ =
  let sent = Sent.let_go (sent [ first ]) ~at_ms:700. in
  run sent ~from_ms:500. ~to_ms:1_000. [ hold 200; still 300 ]

(* Long after a battle the sticks from before it are forgotten. *)
let what_is_kept_ends_when_asked _ =
  let after = batch ~from_ms:9_000. [ hold 4_000 ] in
  let sent = Sent.add (Sent.let_go (sent [ first ]) ~at_ms:700.) after in
  assert_that
    (Sent.kept sent ~from_ms:500. ~to_ms:10_000.)
    (pair (near 700.)
       (elements_are [ equal_to (still 8_300); equal_to (hold 1_000) ]))

let when_the_stick_was_let_go_until _ =
  let after = batch ~from_ms:2_000. [ hold 4_000 ] in
  let stood = Sent.add (Sent.let_go (sent [ first ]) ~at_ms:700.) after in
  let until sent = Sent.stood_until sent ~from_ms:0. ~to_ms:2_500. in
  assert_that (until stood) (near 2_000.);
  assert_that (until (sent [ first ])) (near 2_500.)

let only_what_was_asked_for_by_then _ =
  let dodge =
    batch ~turned:true ~asked_ms:900. ~from_ms:1_000. [ hold ~deg:30. 900 ]
  in
  let sent = sent [ first; dodge ] in
  run (Sent.asked_by sent 800.) ~from_ms:900. ~to_ms:1_100. [ hold 200 ];
  assert_that (Sent.turned_since sent 800.) (equal_to true);
  assert_that (Sent.turned_since sent 900.) (equal_to false)

(* {1 Where the walk is on the new stretch} *)

let worked_out : Start.worked_out = { asked_ms = 1_000.; start_ms = 2_000. }

let really ?(begin_ms = 2_000.) batches =
  Start.really ~yaw (sent batches) worked_out ~begin_ms

let dodged ~from_ms deg = batch ~from_ms [ hold ~deg 3_000 ]

(* It was to run straight on, and ran 1 s to the right. *)
let one_unknown_turn _ =
  assert_that (really [ first; dodged ~from_ms:900. 30. ]) (starts_at (0., 0.));
  assert_that
    (really [ first; dodged ~from_ms:1_001. 90. ])
    (starts_at (-0.999, 0.999))

let out_and_back_again _ =
  assert_that
    (really [ first; dodged ~from_ms:1_001. 90.; dodged ~from_ms:1_501. 0. ])
    (starts_at (-0.5, 0.5))

let sticks_that_begin_late _ =
  assert_that (really ~begin_ms:2_200. [ first ]) (starts_at (0.2, 0.))

(* A turn of the camera from 1 to 1.5 s, cut at 1.2 s by sticks that make 0.2 s
   more of it: 0.1 s is missing. *)
let a_camera_turn_cut _ =
  let first = batch ~from_ms:0. [ hold 1_000; hold ~camera:1. 500; hold 3_000 ]
  and next = batch ~from_ms:1_200. [ hold ~camera:1. 200; hold 3_000 ] in
  assert_that
    (really [ first; next ])
    (field (fun (s : Start.t) -> s.turned) (near (-10.)))

let the_way_stays _ =
  let half = sqrt 0.5 in
  assert_that
    (Start.change_of_line ~before:(0., 1.) ~after:(half, half))
    (near (-45.))

let () =
  run_test_tt_main
    ("stretch start"
    >::: [
           "each until the next began" >:: each_until_the_next_began;
           "let go where they ran out" >:: let_go_where_they_ran_out;
           "nothing from a battle on" >:: nothing_from_a_battle_on;
           "what is kept" >:: what_is_kept_ends_when_asked;
           "let go until" >:: when_the_stick_was_let_go_until;
           "only what was asked for by then" >:: only_what_was_asked_for_by_then;
           "one unknown turn" >:: one_unknown_turn;
           "out and back again" >:: out_and_back_again;
           "sticks that begin late" >:: sticks_that_begin_late;
           "a camera turn cut" >:: a_camera_turn_cut;
           "the way stays" >:: the_way_stays;
         ])
