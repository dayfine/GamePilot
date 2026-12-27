(* Sv_avoid.Player_pace, and what a track's speed is worth to a player who runs
   by: looks 33 ms apart, as the daemon gives them. *)
open OUnit2
open Matchers
module Tracks = Sv_avoid.Pokemon_tracks
module Pace = Sv_avoid.Player_pace
module Frame = Sv_motion.Plane_frame

let scale = Tracks.by_tilt
let look_ms = 33.
let dt = Units.Time_duration.of_ms look_ms
let near v = float_equal ~epsilon:0.02 v
let is (a, b) = pair (near a) (near b)

let run_to ?(until = 90) at =
  List.fold_left
    (fun pace i -> Pace.moved pace ~at:(at i) ~dt)
    Pace.unknown (List.init until Fun.id)

(* The player's place after this many looks at a run along the plane. *)
let running i = (look_ms /. 1000. *. float_of_int i, 0.)

let evened_out _ =
  assert_that (Pace.speed Pace.unknown) (is (0., 0.));
  assert_that (Pace.speed (run_to running)) (is (1., 0.));
  assert_that (fst (Pace.speed (run_to ~until:16 running))) (near 0.63)

let unknown_after_a_leap _ =
  let pace = Pace.moved (run_to running) ~at:(9., 9.) ~dt in
  assert_that (Pace.speed pace) (is (0., 0.))

(* A step as long as this is a place put right, one just shorter a run. *)
let how_long_a_step_may_be _ =
  let stepped far =
    Pace.speed
      (Pace.moved (run_to running) ~at:(fst (running 89) +. far, 0.) ~dt)
  in
  assert_that (fst (stepped 0.99)) (gt (module Float_ord) 1.);
  assert_that (stepped 1.01) (is (0., 0.));
  let aside = Pace.moved (run_to running) ~at:(fst (running 89), 1.01) ~dt in
  assert_that (Pace.speed aside) (is (0., 0.))

(* Two looks at one time: the later place is kept, and the speed. *)
let no_time_between _ =
  let at = running 90 in
  let pace =
    Pace.moved (run_to running) ~at ~dt:(Units.Time_duration.of_ms 0.)
  in
  assert_that (Pace.speed pace) (is (1., 0.));
  let on = Pace.moved pace ~at:(running 91) ~dt in
  assert_that (Pace.speed on) (is (1., 0.))

(* The new plane lies 90 degrees to the right of the old. *)
let carried_onto_another_plane _ =
  let from : Frame.t = { at = running 89; heading = 90. }
  and onto : Frame.t = { at = (5., 5.); heading = 0. } in
  let pace = Pace.carried ~from ~onto (run_to running) in
  assert_that (Pace.speed pace) (is (0., -1.));
  let on = Pace.moved pace ~at:(5., 5. -. (look_ms /. 1000.)) ~dt in
  assert_that (Pace.speed on) (is (0., -1.))

let beyond pace speed want =
  assert_that (Pace.beyond pace speed) (float_equal ~epsilon:0.001 want)

let what_runs_along_is_no_sign _ =
  beyond (1., 0.) (0.5, 0.) 0.;
  beyond (0.6, 0.8) (0.3, 0.4) 0.;
  beyond (0.6, -0.8) (0.3, -0.4) 0.;
  beyond (1., 0.) (0.5, 0.3) 0.3

(* At a slower run it is a share of that. *)
let up_to_nine_tenths_of_the_pace _ =
  beyond (1., 0.) (0.89, 0.) 0.;
  beyond (1., 0.) (1.2, 0.) 0.3;
  beyond (0.5, 0.) (0.6, 0.) 0.15

let a_speed_against_or_across_it_counts_whole _ =
  beyond (1., 0.) (-0.5, 0.) 0.5;
  beyond (1., 0.) (0., -0.5) 0.5;
  beyond (1., 0.) (-0.3, 0.4) 0.5

let a_player_who_hardly_moves_carries_nothing _ =
  beyond (0.09, 0.) (0.05, 0.) 0.05;
  beyond (0.11, 0.) (0.05, 0.) 0.;
  beyond (0., 0.) (0.5, 0.) 0.5

(* The speed counted at each look of a Pokémon read at [read i], (ahead, side)
   from the player who runs along the plane, with the time of the look. *)
let speeds read =
  let look (tracks, pace, speeds) i =
    let at = running i in
    let from : Frame.t = { at; heading = 0. } in
    let pace = Pace.moved pace ~at ~dt in
    let tracks =
      Tracks.seen ~scale ~from
        (Tracks.moved ~scale ~from ~dt tracks)
        [ Frame.placed from (read i) ]
    in
    let speed = Tracks.speed ~scale ~pace:(Pace.speed pace) ~walk:at in
    let counted = List.map speed tracks in
    let known = List.filter (fun v -> v <> (0., 0.)) counted in
    let ms = look_ms *. float_of_int i in
    (tracks, pace, speeds @ List.map (fun v -> (ms, v)) known)
  in
  let _, _, speeds =
    List.fold_left look ([], Pace.unknown, []) (List.init 60 Fun.id)
  in
  speeds

(* It stands 5 ahead; the reader has it at half its distance, a little off in
   and out by turns, each error lasting some looks. *)
let read_too_near i =
  let away = 5. -. fst (running i) in
  let off = 0.03 *. sin (float_of_int i /. 3.) in
  (away *. (0.5 +. off), 0.1 *. away)

let one_that_stands_has_no_speed _ =
  assert_that (speeds read_too_near) (elements_are [])

let first_known read =
  match speeds read with
  | (ms, _) :: _ -> ms
  | [] -> assert_failure "no speed was believed"

(* Read where they are: one comes at the player from ahead, one walks across. *)
let walking_ones_are_known_in_time _ =
  let t i = fst (running i) in
  let charges i = (5. -. (2.1 *. t i), 0.2)
  and crosses i = (3. -. t i, -1. +. (0.5 *. t i)) in
  assert_that (first_known charges) (float_equal ~epsilon:40. 630.);
  assert_that (first_known crosses) (float_equal ~epsilon:40. 630.)

(* It walks across, and a little the player's way: that part is no sign that it
   walks, and is given with the rest. *)
let the_speed_given_is_the_whole_one _ =
  let t i = fst (running i) in
  let read i = (3. -. (0.7 *. t i), -1.5 +. t i) in
  match List.rev (speeds read) with
  | (_, last) :: _ -> assert_that last (is (0.3, 1.))
  | [] -> assert_failure "no speed was believed"

let () =
  run_test_tt_main
    ("Sv_avoid.Player_pace"
    >::: [
           "evened out" >:: evened_out;
           "unknown after a leap" >:: unknown_after_a_leap;
           "how long a step may be" >:: how_long_a_step_may_be;
           "no time between" >:: no_time_between;
           "what runs along is no sign" >:: what_runs_along_is_no_sign;
           "up to nine tenths of the pace" >:: up_to_nine_tenths_of_the_pace;
           "a speed against or across it counts whole"
           >:: a_speed_against_or_across_it_counts_whole;
           "a player who hardly moves carries nothing"
           >:: a_player_who_hardly_moves_carries_nothing;
           "carried onto another plane" >:: carried_onto_another_plane;
           "one that stands has no speed" >:: one_that_stands_has_no_speed;
           "walking ones are known in time" >:: walking_ones_are_known_in_time;
           "the speed given is the whole one"
           >:: the_speed_given_is_the_whole_one;
         ])
