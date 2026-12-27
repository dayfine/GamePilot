(* Sv_avoid.Dodge_ways: how good a way is past made-up Pokémon and rocks around a
   walk at the start of a straight line. *)
open OUnit2
open Matchers
open Made_up_tracks
module Ways = Sv_avoid.Dodge_ways

let near v = float_equal ~epsilon:0.02 v
let is want = equal_to ~printer:string_of_bool want
let nothing_asked = equal_to ~printer:string_of_float Float.infinity
let ms = Units.Time_duration.of_ms

(* Seen often enough, but all within a moment. *)
let just_seen (t : Tracks.track) = { t with seen_for = ms 50. }
let not_seen_for time (t : Tracks.track) = { t with unseen_for = ms time }

let seen_once place =
  Tracks.standing ~along:(fst place) ~across:(snd place) ~hits:1

let ways ?(at = (0., 0.)) ?(heading = 0.) ?(pace = (0., 0.)) ?(rocks = [])
    ?(known = []) tracks : Ways.t =
  { at; heading; pace; tracks; rocks; known }

(* Straight on, this far to the right of the walk's line. *)
let beside across after = (after, across)

(* The nearest the way comes to the Pokémon's middle, less 0.6. *)
let past_one_that_stands _ =
  let two_ahead = ways [ standing (2., 0.) ] in
  assert_that (Ways.pokemon_room two_ahead 0.) (near (-0.6));
  assert_that (Ways.pokemon_room two_ahead 30.) (near 0.4);
  assert_that (Ways.line_room two_ahead (beside 0.8)) (near 0.2);
  assert_that
    (Ways.pokemon_room (ways [ standing (2., 0.); standing (1., 0.5) ]) 30.)
    (near (-0.53));
  assert_that (Ways.pokemon_room (ways []) 0.) nothing_asked

let from_where_the_walk_is_and_looks _ =
  let ways = ways ~at:(1., 1.) ~heading:90. [ standing (1., 3.) ] in
  assert_that (Ways.pokemon_room ways 0.) (near (-0.6));
  assert_that (Ways.pokemon_room ways (-30.)) (near 0.4)

let not_believed_not_minded _ =
  let not_minded track =
    let ways = ways [ track ] in
    assert_that (Ways.pokemon_room ways 0.) nothing_asked;
    assert_that (Ways.line_room ways (beside 0.)) nothing_asked;
    assert_that (Ways.room_at ways ~after:0. (2., 0.)) nothing_asked
  in
  not_minded (seen_once (2., 0.));
  not_minded (just_seen (standing (2., 0.)))

let one_left_behind_asks_nothing _ =
  let ways = ways [ standing (-0.2, 0.1) ] in
  assert_that (Ways.pokemon_room ways 0.) nothing_asked;
  assert_that (Ways.line_room ways (beside 0.)) nothing_asked

(* It crosses at half the player's speed: the way that would meet it is judged
   by where it will be, and by where it stands too. *)
let past_one_that_walks _ =
  let ways = ways [ walking ~speed:(0., -0.5) (2., 1.) ] in
  assert_that (Ways.pokemon_room ways 0.) (near (-0.6));
  assert_that (Ways.pokemon_room ways 26.57) (near (-0.6));
  assert_that (Ways.line_room ways (beside 0.)) (near (-0.6));
  assert_that (Ways.line_room ways (beside 1.)) (near (-0.6));
  assert_that (Ways.room_at ways ~after:2. (2., 0.)) (near (-0.6));
  assert_that (Ways.room_at ways ~after:2. (2., 1.)) (near (-0.6))

(* A speed as uncertain as this one is none: it is taken to stand. *)
let past_one_that_may_walk _ =
  let sure = walking ~speed:(0., -0.5) (2., 1.) in
  let room track = Ways.pokemon_room (ways [ track ]) 0. in
  assert_that (room sure) (near (-0.6));
  assert_that (room { sure with speed_sigma = 0.3 }) (near 0.4)

(* Read too near by a player who runs to the right of the line, it seems to come
   along: it is judged where it stands. *)
let past_one_that_runs_along _ =
  let along = walking ~speed:(0.3, 0.4) (2., -1.2) in
  let room pace = Ways.pokemon_room (ways ~pace [ along ]) 0. in
  assert_that (room (0.6, 0.8)) (near 0.6);
  assert_that (room (0.6, -0.8)) (lt (module Float_ord) 0.)

(* It comes at half the player's speed: 0.1 off at the end of what is judged. *)
let past_one_that_comes _ =
  let ways = ways [ walking ~speed:(-0.5, 0.) (4., 0.) ] in
  assert_that (Ways.pokemon_room ways 0.) (near (-0.5));
  assert_that (Ways.line_room ways (beside 0.)) (near (-0.5))

(* 4 on is past what a way is judged over, 2.6: it is 1.4 off then. *)
let judged_only_so_far _ =
  let ways = ways [ standing (4., 0.) ] in
  assert_that (Ways.pokemon_room ways 0.) (near 0.8);
  assert_that (Ways.pokemon_room ~horizon:3. ways 0.) (near 0.4);
  assert_that (Ways.line_room ways (beside 0.)) (near 0.8);
  assert_that (Ways.line_room ~horizon:3. ways (beside 0.)) (near 0.4)

(* It walks across from the right: a turn to that side passes behind it. *)
let in_front_of_a_walking_one _ =
  let crosses ?(speed = (0., -1.)) deg =
    Ways.crosses_in_front (ways [ walking ~speed (1.5, 1.5) ]) deg
  in
  assert_that (crosses (-15.)) (is true);
  assert_that (crosses 60.) (is false);
  assert_that (crosses (-120.)) (is false);
  assert_that (crosses ~speed:(0., -0.15) 30.) (is false);
  assert_that (crosses ~speed:(0., -0.25) 30.) (is true)

let in_front_of_one_of_two _ =
  let two = [ standing (1.5, -1.5); walking ~speed:(0., -1.) (1.5, 1.5) ] in
  assert_that (Ways.crosses_in_front (ways two) (-15.)) (is true)

(* What it passes well clear of, or leaves at once, it does not cross. *)
let not_in_front_of_one_far_off _ =
  let crosses place =
    Ways.crosses_in_front (ways [ walking ~speed:(0., -0.3) place ]) 0.
  in
  assert_that (crosses (1.5, 1.2)) (is true);
  assert_that (crosses (1.5, 2.2)) (is false);
  assert_that (crosses (-0.5, 0.8)) (is false)

let all_passed _ =
  let passed ?heading tracks = Ways.all_passed (ways ?heading tracks) in
  let behind = not_seen_for 500. (standing (-1., 0.)) in
  assert_that (passed []) (is false);
  assert_that (passed [ behind ]) (is true);
  assert_that (passed [ behind; standing (1., 0.) ]) (is false);
  assert_that (passed [ standing (-1., 0.) ]) (is false);
  assert_that (passed [ not_seen_for 500. (standing (-0.2, 0.)) ]) (is false);
  assert_that (passed ~heading:180. [ behind ]) (is false);
  let from_farther_back = ways ~at:(-2., 0.) [ behind ] in
  assert_that (Ways.all_passed from_farther_back) (is false);
  assert_that (passed [ not_seen_for 500. (seen_once (-1., 0.)) ]) (is false)

(* One passed is taken to stand: it no longer comes after the walk. *)
let one_passed_stands _ =
  let after_it = walking ~speed:(1.5, 0.) (-1., 0.) in
  let room track = Ways.room_at (ways [ track ]) ~after:1. (0.5, 0.) in
  assert_that (room after_it) (near (-0.6));
  assert_that (room (not_seen_for 500. after_it)) (near 0.9)

(* A rock needs 0.2, ground known 0.1 more. *)
let rocks_count_beside_pokemon _ =
  let pokemon = [ standing (2., 0.) ] in
  let seen = ways ~rocks:[ (1., 0.5) ] pokemon
  and known = ways ~known:[ (1., 0.5) ] pokemon in
  assert_that (Ways.room (ways pokemon) (beside 0.8)) (near 0.2);
  assert_that (Ways.room seen (beside 0.8)) (near 0.1);
  assert_that (Ways.room known (beside 0.8)) (near 0.);
  assert_that (Ways.room_at (ways pokemon) ~after:0. (1., 0.8)) (near 0.68);
  assert_that (Ways.room_at seen ~after:0. (1., 0.8)) (near 0.1);
  assert_that (Ways.room_at known ~after:0. (1., 0.8)) (near 0.)

(* A rock seen is judged over 1.5, ground known as far as a Pokémon, 2.6. *)
let known_ground_farther_on _ =
  let rock = [ (3., 0.) ] in
  assert_that (Ways.room (ways ~rocks:rock []) (beside 0.)) (near 1.3);
  assert_that (Ways.room (ways ~known:rock []) (beside 0.)) (near 0.1)

let several _ =
  let several tracks = Ways.several (ways tracks) in
  assert_that (several [ standing (1., 0.) ]) (is false);
  assert_that (several [ standing (1., 0.); seen_once (2., 0.) ]) (is false);
  assert_that (several [ standing (1., 0.); standing (2., 0.) ]) (is true);
  let passed = not_seen_for 500. (standing (-1., 0.)) in
  assert_that (several [ standing (1., 0.); passed ]) (is true)

let () =
  run_test_tt_main
    ("Sv_avoid.Dodge_ways"
    >::: [
           "past one that stands" >:: past_one_that_stands;
           "from where the walk is" >:: from_where_the_walk_is_and_looks;
           "not believed, not minded" >:: not_believed_not_minded;
           "one left behind asks nothing" >:: one_left_behind_asks_nothing;
           "past one that walks" >:: past_one_that_walks;
           "past one that may walk" >:: past_one_that_may_walk;
           "past one that runs along" >:: past_one_that_runs_along;
           "past one that comes" >:: past_one_that_comes;
           "in front of one of two" >:: in_front_of_one_of_two;
           "judged only so far" >:: judged_only_so_far;
           "in front of a walking one" >:: in_front_of_a_walking_one;
           "not in front of one far off" >:: not_in_front_of_one_far_off;
           "all passed" >:: all_passed;
           "one passed stands" >:: one_passed_stands;
           "rocks count beside Pokémon" >:: rocks_count_beside_pokemon;
           "known ground farther on" >:: known_ground_farther_on;
           "several" >:: several;
         ])
