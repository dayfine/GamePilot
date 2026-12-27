(* Sv_avoid.Pokemon_tracks and Axis_filter: what is believed of a Pokémon does
   not depend on how the walk's plane lies under the player who sees it. *)
open OUnit2
open Matchers
module Tracks = Sv_avoid.Pokemon_tracks
module Filter = Sv_avoid.Axis_filter
module Frame = Sv_motion.Plane_frame

let scale = Tracks.by_tilt
let ms = Units.Time_duration.of_ms
let near v = float_equal ~epsilon:1e-3 v
let origin : Frame.t = { at = (0., 0.); heading = 0. }

(* Pictures 0.2 s apart by a player who stands: the places of each, (ahead,
   side) from the player. *)
let look viewer tracks places =
  Tracks.moved ~scale ~from:viewer ~dt:(ms 200.) tracks |> fun tracks ->
  Tracks.seen ~scale ~from:viewer tracks (List.map (Frame.placed viewer) places)

(* One comes from far off, its distance read badly, is not seen for a while and
   stopped meanwhile; one beside the player leaves the picture; one is read far
   nearer on one line of sight. *)
let before = [ [ (7., 1.); (1., 1.) ]; [ (6.2, 1.); (1., 1.1) ] ]

let before =
  before
  @ [
      [ (6.6, 0.9); (1., 1.2); (3., -2.) ];
      [ (5.6, 0.9); (1., 1.3); (3., -2.) ];
      [ (5.7, 0.8); (1., 1.4); (2.2, -1.6) ];
      [ (5.2, 0.8); (3., -2.) ];
    ]

let later = [ [ (3., -2.) ]; [ (3., -2.) ]; [ (5.2, 0.8) ]; [ (5.1, 0.8) ] ]

type believed = {
  place : float * float;  (** (ahead, side) from the player *)
  hits : int;
  sigma : float;
  speed_sigma : float;
  speed : float * float;  (** the same way *)
}

let believed viewer (t : Tracks.track) =
  {
    place = Frame.seen_from viewer (t.along, t.across);
    hits = t.hits;
    sigma = t.sigma;
    speed_sigma = t.speed_sigma;
    speed =
      Frame.along_axes viewer.heading (Tracks.speed ~scale ~walk:viewer.at t);
  }

let same want =
  let two (a, b) = pair (near a) (near b) in
  all_of
    [
      field (fun b -> b.place) (two want.place);
      field (fun b -> b.hits) (equal_to want.hits);
      field (fun b -> b.sigma) (near want.sigma);
      field (fun b -> b.speed_sigma) (near want.speed_sigma);
      field (fun b -> b.speed) (two want.speed);
    ]

let see viewer = List.fold_left (look viewer)
let straight = see origin (see origin [] before) later

let as_straight viewer tracks =
  assert_that
    (List.map (believed viewer) tracks)
    (elements_are (List.map (fun t -> same (believed origin t)) straight))

let viewers : Frame.t list =
  [
    { at = (-2., 3.); heading = 70. };
    { at = (9., 1.); heading = 180. };
    { at = (4., -6.); heading = -40. };
  ]

let whichever_way_the_plane_lies _ =
  assert_that straight (size_is 3);
  List.iter
    (fun viewer -> as_straight viewer (see viewer (see viewer [] before) later))
    viewers

(* Where it is, and where it was seen last, from the player. *)
let seen_and_last viewer (t : Tracks.track) =
  let from = Frame.seen_from viewer in
  (from (t.along, t.across), from t.last_at)

let stays t =
  let two (a, b) = pair (near a) (near b) in
  let place, last = seen_and_last origin t in
  pair (two place) (two last)

(* The plane is laid anew under the player half way. *)
let carried_onto_another_plane _ =
  let carry onto =
    let tracks = Tracks.carried ~from:origin ~onto (see origin [] before) in
    assert_that
      (List.map (seen_and_last onto) tracks)
      (elements_are (List.map stays (see origin [] before)));
    as_straight onto (see onto tracks later)
  in
  List.iter carry viewers

(* The player looks another way: the place and the speed are the ground's, and
   the error is still along where the camera looked before. *)
let the_camera_turns _ =
  let coming i = [ (5. -. (0.2 *. float_of_int i), 0.) ] in
  let tracks = see origin [] (List.init 8 coming) in
  let after =
    Tracks.seen ~scale ~from:{ origin with heading = 90. } tracks []
  in
  let place (t : Tracks.track) = (t.along, t.across) in
  let speed t = Tracks.speed ~scale ~walk:(0., 0.) t in
  let same (t : Tracks.track) =
    let (x, y), (va, vc) = (place t, speed t) in
    all_of
      [
        field place (pair (near x) (near y));
        field speed (pair (near va) (near vc));
        field (fun (t : Tracks.track) -> t.axes) (near 90.);
        field (fun (t : Tracks.track) -> t.a.pp) (near t.c.pp);
        field (fun (t : Tracks.track) -> t.c.pp) (near t.a.pp);
      ]
  in
  assert_that (List.map speed tracks)
    (elements_are [ pair (float_equal ~epsilon:0.05 (-1.)) (near 0.) ]);
  assert_that after (elements_are (List.map same tracks))

(* Its speed is 2.5 times as large as it is unsure: enough for one that comes at
   the walk, not for one that goes away from it. *)
let sooner_for_one_coming_at_the_walk _ =
  let stands = Tracks.standing ~along:2. ~across:0. ~hits:3 in
  let walks =
    { stands with a = { stands.a with vel = -1. }; speed_sigma = 0.4 }
  in
  let speed walk = Tracks.speed ~scale ~walk walks in
  assert_that (speed (0., 0.)) (pair (near (-1.)) (near 0.));
  assert_that (speed (4., 0.)) (pair (near 0.) (near 0.))

(* By 60 degrees: a quarter of one axis's variance, three of the other's. *)
let both_axes_turned _ =
  let a : Filter.t = { pos = 1.; vel = 0.5; pp = 0.4; pv = 0.08; vv = 0.8 }
  and b : Filter.t = { pos = 0.; vel = 1.; pp = 0.8; pv = 0.04; vv = 0.4 } in
  let turned_a, turned_b = Filter.turned ~c:0.5 ~s:(sqrt 0.75) a b in
  let is (want : Filter.t) =
    all_of
      [
        field (fun (x : Filter.t) -> x.pos) (near want.pos);
        field (fun (x : Filter.t) -> x.vel) (near want.vel);
        field (fun (x : Filter.t) -> x.pp) (near want.pp);
        field (fun (x : Filter.t) -> x.pv) (near want.pv);
        field (fun (x : Filter.t) -> x.vv) (near want.vv);
      ]
  in
  assert_that turned_a
    (is { pos = 0.5; vel = 1.116; pp = 0.7; pv = 0.05; vv = 0.5 });
  assert_that turned_b
    (is { pos = -0.866; vel = 0.067; pp = 0.5; pv = 0.07; vv = 0.7 })

let () =
  run_test_tt_main
    ("Sv_avoid.Pokemon_tracks on the plane"
    >::: [
           "whichever way the plane lies" >:: whichever_way_the_plane_lies;
           "carried onto another plane" >:: carried_onto_another_plane;
           "the camera turns" >:: the_camera_turns;
           "sooner for one coming at the walk"
           >:: sooner_for_one_coming_at_the_walk;
           "both axes turned" >:: both_axes_turned;
         ])
