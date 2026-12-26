(* Sv_walk.Dodge_ways, Rock_room and Way_through: how good a way is past made-up
   Pokémon and rocks around a walk at the start of a straight line. *)
open OUnit2
open Matchers
module Ways = Sv_walk.Dodge_ways
module Through = Sv_walk.Way_through
module Tracks = Sv_walk.Pokemon_tracks
module Rocks = Sv_walk.Rock_room

let near v = float_equal ~epsilon:0.02 v
let is want = equal_to ~printer:string_of_bool want

let standing (along, across) =
  Tracks.standing ~along ~across ~hits:Tracks.confirm_hits

(* One that has walked at this speed long enough to be sure of it, and is at
   this place when the walk is at (0, 0). *)
let walking ~speed:(va, vc) (along, across) =
  let scale = Tracks.by_tilt and pictures = 12 and step = 0.2 in
  let seen tracks i =
    let before = step *. float_of_int (pictures - i) in
    let place = (along -. (va *. before), across -. (vc *. before)) in
    let moved =
      Tracks.moved ~scale ~walk:(0., 0.) ~dt_ms:(step *. 1000.) tracks
    in
    Tracks.seen ~scale moved [ place ]
  in
  List.fold_left seen [] (List.init (pictures + 1) Fun.id)

let ways ?(rocks = []) tracks : Ways.t =
  { at = (0., 0.); heading = 0.; tracks; rocks }

(* The nearest the way comes to the Pokémon's middle, less 0.6. *)
let room_past_one_that_stands _ =
  let ways = ways [ standing (2., 0.) ] in
  assert_that (Ways.pokemon_room ways 0.) (near (-0.6));
  assert_that (Ways.pokemon_room ways 30.) (near 0.4);
  assert_that (Ways.line_room ways (fun s -> (s, 0.8))) (near 0.2)

let one_left_behind_asks_nothing _ =
  assert_that
    (Ways.pokemon_room (ways [ standing (-0.2, 0.1) ]) 0.)
    (equal_to ~printer:string_of_float Float.infinity)

(* It walks across from the right: a turn to that side passes behind it. *)
let in_front_of_a_walking_one _ =
  let ways = ways (walking ~speed:(0., -1.) (1.5, 1.5)) in
  assert_that (Ways.crosses_in_front ways (-15.)) (is true);
  assert_that (Ways.crosses_in_front ways 30.) (is false)

let all_passed _ =
  let behind = { (standing (-1., 0.)) with unseen_ms = 500. } in
  assert_that (Ways.all_passed (ways [])) (is false);
  assert_that (Ways.all_passed (ways [ behind ])) (is true);
  assert_that (Ways.all_passed (ways [ behind; standing (1., 0.) ])) (is false)

(* A rock needs 0.2, and touching one is worse than any Pokémon. *)
let room_past_a_rock _ =
  let along points across = Rocks.along points (fun s -> (s, across)) in
  assert_that (along [ (1., 0.) ] 0.5) (near 0.3);
  assert_that (along [ (1., 0.) ] 0.) (near (-2.2));
  assert_that
    (along [ (-1., 0.) ] 0.)
    (equal_to ~printer:string_of_float Float.infinity)

let a_rock_counts_beside_a_pokemon _ =
  let ways = ways ~rocks:[ (1., 0.5) ] [ standing (2., 0.) ] in
  assert_that (Ways.room ways (fun s -> (s, 0.8))) (near 0.1)

let turns = [ -45.; -30.; -15.; 0.; 15.; 30.; 45. ]

let first_through tracks =
  let room : Sv_walk.Free_way.room = { left = 1.5; right = 1.5 } in
  let pose =
    Sv_nav.Walk_pose.on_path (Sv_nav.Recorded_path.straight ~length:20.)
  in
  let through = Through.make (ways tracks) { pose; room } in
  List.nth_opt (Through.best through ~held:0. turns) 0

let turned want = is_some_and (near want)

(* Two so far apart that the middle is clear: straight on between them. *)
let between_two _ =
  assert_that
    (first_through [ standing (1.5, 0.8); standing (1.5, -0.8) ])
    (turned 0.)

(* Two side by side with no way between, the free side on the left. *)
let round_two _ =
  assert_that
    (first_through [ standing (1.8, 0.1); standing (1.8, 0.7) ])
    (turned (-30.))

let () =
  run_test_tt_main
    ("Sv_walk.Dodge_ways"
    >::: [
           "past one that stands" >:: room_past_one_that_stands;
           "one left behind asks nothing" >:: one_left_behind_asks_nothing;
           "in front of a walking one" >:: in_front_of_a_walking_one;
           "all passed" >:: all_passed;
           "past a rock" >:: room_past_a_rock;
           "a rock beside a Pokémon" >:: a_rock_counts_beside_a_pokemon;
           "between two" >:: between_two;
           "round two" >:: round_two;
         ])
