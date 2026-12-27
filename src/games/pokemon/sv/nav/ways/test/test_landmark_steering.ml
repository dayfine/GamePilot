(* A leg run toward a landmark by its general direction
   (Sv_ways.Landmark_steering): made-up pictures for each rule, then the last leg
   to Station 3 of three console walks. station_3_lawn.json holds what those
   walks' own pictures and sticks say, and the moves the
   Python tool that steered them lays from just that; the moves here must be the
   same. *)
open OUnit2
open Matchers
module Steering = Sv_ways.Landmark_steering
module Motion = Sv_motion.Motion
module Args = Sv_rules.Walk_args
module Json = Yojson.Safe.Util

let near = float_equal ~epsilon:1e-3
let leg = { Steering.heading = -35.; unseen_ms = 24600.; longest_ms = 41700. }
let huts right = { Steering.edge_below = None; landmark_right = Some right }
let nothing = { Steering.edge_below = None; landmark_right = None }

(* The leg from time 0, after pictures of (ms, where the camera points, view). *)
let after pictures =
  List.fold_left
    (fun t (at_ms, points, view) -> Steering.look t ~at_ms ~points view)
    (Steering.start leg ~at_ms:0.)
    pictures

let aim pictures = Steering.aim (after pictures)

let test_two_finds_make_a_landmark _ =
  assert_that (aim []) (near (-35.));
  assert_that (aim [ (200., -30., huts 5.) ]) (near (-35.));
  assert_that
    (aim [ (200., -30., huts 5.); (2200., -20., huts (-11.)) ])
    (near (-31.));
  (* Too long after the first, too far beside it, and out of the way. *)
  assert_that
    (aim [ (200., -30., huts 5.); (2201., -20., huts (-11.)) ])
    (near (-35.));
  assert_that
    (aim [ (200., -30., huts 5.); (400., -30., huts 11.1) ])
    (near (-35.));
  assert_that (aim [ (200., 0., huts 1.); (400., 0., huts 1.) ]) (near (-35.))

let test_an_unseen_landmark_stays_where_it_was _ =
  assert_that
    (aim
       [ (200., -30., huts 5.); (400., -30., huts 5.); (9000., -30., nothing) ])
    (near (-25.))

let test_bearings_wrap _ =
  let t = Steering.start { leg with heading = 175. } ~at_ms:0. in
  let look t at_ms = Steering.look t ~at_ms ~points:170. (huts 15.) in
  let moves =
    Steering.next_moves
      (look (look t 100.) 200.)
      nothing
      { points = 175.; tilted = 0.; run_ms = 1000. }
  in
  (* 185 is 10 to the right of 175. *)
  assert_that (List.hd moves).Args.right_stick (pair (near 0.35) (near 0.))

let test_lost _ =
  let seen = after [ (200., -30., huts 5.); (20000., -30., huts 5.) ] in
  let sure = Steering.look seen ~at_ms:20200. ~points:(-30.) (huts 5.) in
  assert_that (Steering.lost seen ~at_ms:24600.) is_none;
  assert_that
    (Steering.lost seen ~at_ms:24700.)
    (is_some_and (equal_to (Steering.Unseen 24700.)));
  assert_that (Steering.lost sure ~at_ms:41700.) is_none;
  assert_that
    (Steering.lost sure ~at_ms:41800.)
    (is_some_and (equal_to (Steering.Too_long 41800.)))

(* The first move of the next ones, from a camera that points [off] degrees
   right of the general direction. *)
let first ?(tilted = 0.) ?edge_below off =
  let view = { Steering.edge_below; landmark_right = None } in
  let ahead = { Steering.points = -35. +. off; tilted; run_ms = 3000. } in
  let move = List.hd (Steering.next_moves (after []) view ahead) in
  (move.Args.right_stick, move.hold_ms)

let test_small_steps _ =
  let push x y ms = equal_to ((x, y), ms) in
  assert_that (first 2.9) (push 0. 0. 3000);
  assert_that (first 3.08) (push (-0.35) 0. 100);
  assert_that (first (-90.)) (push 0.35 0. 390);
  assert_that (first 0. ~edge_below:(-5.9)) (push 0. 0. 3000);
  assert_that (first 0. ~edge_below:(-20.)) (push 0. 0.35 210);
  assert_that (first 0. ~edge_below:20.) (push 0. (-0.35) 163);
  (* What the sticks still tilt after the picture counts. *)
  assert_that (first 0. ~edge_below:(-20.) ~tilted:(-15.)) (push 0. 0. 3000)

(* The recorded legs. *)

let ms json = float_of_int (Json.to_int json)

let right_stick json : Args.stick_move =
  match Json.to_list json with
  | [ x; y; hold ] ->
      {
        x = 0.;
        y = 1.;
        right_stick = (Json.to_number x, Json.to_number y);
        hold_ms = Json.to_int hold;
        jump = false;
        dash = false;
      }
  | _ -> assert_failure "a right stick is x, y, ms"

(* The sticks are told from this long before the leg. *)
let sticks_from_ms = -1000.

(* The camera answers the right stick this much later in a picture. *)
let picture_lag_ms = 180.

(* The tilt the sticks between a picture and the next moves are counted at. *)
let usual_tilt = 24.

(* A set of rows ends this long after its picture. *)
let on_one_picture_ms = 4000.

type laid = { start_ms : float; aim : float; moves : Args.stick_move list }

let laid_of json =
  match Json.to_list json with
  | [ picture; start; aim; _; pushes ] ->
      let moves = List.map right_stick (Json.to_list pushes) in
      (ms picture, { start_ms = ms start; aim = Json.to_number aim; moves })
  | _ -> assert_failure "a set is picture, start, aim, sure, pushes"

let picture_of json =
  match Json.to_list json with
  | [ at; edge; huts ] ->
      let deg = Json.to_number_option in
      (ms at, { Steering.edge_below = deg edge; landmark_right = deg huts })
  | _ -> assert_failure "a picture is ms, edge, huts"

let list_of field json = Json.to_list (Json.member field json)

let same_as wanted (got : laid) =
  assert_that got.aim (float_equal ~epsilon:0.011 wanted.aim);
  assert_that got.moves (elements_are (List.map equal_to wanted.moves))

(* How far the sticks tilt the camera in the span, at its rate at [tilt]. *)
let tilted sticks (span : Motion.span) ~tilt =
  let add (began, sum) (m : Args.stick_move) =
    let ended = began +. float_of_int m.hold_ms in
    let ms = Float.min ended span.until_ms -. Float.max began span.from_ms in
    let rate = Motion.(tilt_rate on_foot) (snd m.right_stick) ~tilt in
    (ended, sum +. (rate *. Float.max 0. ms))
  in
  snd (List.fold_left add (0., 0.) sticks)

let run_again json =
  let sticks = List.map right_stick (list_of "right_stick" json) in
  let heading = Json.to_number (Json.member "heading" json) in
  let span from until : Motion.span =
    { from_ms = from -. sticks_from_ms; until_ms = until -. sticks_from_ms }
  in
  let points until =
    heading +. Motion.(turned on_foot) sticks (span (-.picture_lag_ms) until)
  in
  let next t view at_ms start_ms =
    let shown = at_ms -. picture_lag_ms in
    let tilted = tilted sticks (span shown start_ms) ~tilt:usual_tilt in
    let run_ms = on_one_picture_ms -. (start_ms -. at_ms) in
    Steering.next_moves t view { points = points start_ms; tilted; run_ms }
  in
  let wanted = List.map laid_of (list_of "laid" json) in
  let picture t (at_ms, view) =
    let t =
      Steering.look t ~at_ms ~points:(points (at_ms -. picture_lag_ms)) view
    in
    let () =
      match List.assoc_opt at_ms wanted with
      | None -> ()
      | Some set ->
          same_as set
            {
              set with
              aim = Steering.aim t;
              moves = next t view at_ms set.start_ms;
            }
    in
    assert_that (Steering.lost t ~at_ms) is_none;
    t
  in
  let pictures = List.map picture_of (list_of "pictures" json) in
  ignore (List.fold_left picture (Steering.start leg ~at_ms:0.) pictures);
  List.length wanted

let test_the_recorded_legs _ =
  let recorded = Yojson.Safe.from_file "station_3_lawn.json" in
  assert_that
    (List.map run_again (list_of "legs" recorded))
    (elements_are (List.map equal_to [ 16; 11; 28; 28 ]))

let () =
  run_test_tt_main
    ("landmark_steering"
    >::: [
           "two finds make a landmark" >:: test_two_finds_make_a_landmark;
           "an unseen landmark stays where it was"
           >:: test_an_unseen_landmark_stays_where_it_was;
           "bearings wrap" >:: test_bearings_wrap;
           "lost" >:: test_lost;
           "small steps" >:: test_small_steps;
           "the recorded legs" >:: test_the_recorded_legs;
         ])
