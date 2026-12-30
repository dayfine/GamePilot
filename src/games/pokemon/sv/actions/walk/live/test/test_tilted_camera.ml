(* Sv_walk_live.Tilted_camera: where a sighting stands on the ground, by the tilt.
   The sightings are made up. *)
open OUnit2
open Matchers
module Camera = Sv_walk_live.Tilted_camera

(* A box so tall whose feet are at this pixel of the 1920x1080 frame. *)
let sighting (feet_x, feet_y, h) : Sv_readers.Overworld_pokemon.sighting =
  { x = feet_x -. 20.; y = feet_y -. h; w = 40.; h; grass = 0.8 }

let place (p : Camera.pokemon) = (p.ahead, p.side)
let near v = float_equal ~epsilon:0.06 v
let stands ahead side = field place (pair (near ahead) (near side))

let case (name, feet, want) =
  name >:: fun _ ->
  assert_that (Camera.ground_position ~tilt:14. (sighting feet)) want

(* Each with the height a Pokémon 1.5 m tall shows where it stands, so the
   feet's row alone places it. *)
let level_ground =
  [
    ("at the player's feet", (960., 935., 351.), stands 0. 0.);
    ("near", (960., 649., 209.), stands 0.5 0.);
    ("ahead", (960., 528., 149.), stands 1. 0.);
    ("far ahead", (960., 388., 80.), stands 2.5 0.);
    ("ahead and right", (1408., 528., 149.), stands 1. 0.6);
    ("beside on the left", (391., 686., 228.), stands 0.4 (-0.5));
  ]

(* The feet's row misplaces a Pokémon off level ground; its height on screen
   bounds the depth. *)
let sloping_ground =
  [
    ( "small at the player's feet: on lower ground, as near as a small one",
      (960., 870., 60.),
      stands 1.3 0. );
    ( "large far up the ground: on a rise, as far as a tall one",
      (960., 400., 200.),
      stands 1.5 0. );
    ( "above the horizon: as far as one 1.5 m tall",
      (960., 160., 60.),
      stands 3.4 0. );
  ]

(* The same picture means a nearer Pokémon under a camera looking down more. *)
let the_tilt_moves_the_place _ =
  let ahead ~tilt =
    (Camera.ground_position ~tilt (sighting (960., 550., 150.))).ahead
  in
  assert_that (ahead ~tilt:14.) (near 0.88);
  assert_that (ahead ~tilt:30.) (near 0.46)

let on_the_ground (name, pixel, want) =
  name >:: fun _ -> assert_that (Camera.on_ground ~tilt:14. pixel) want

(* Feet with no height to go by. *)
let pixels_on_the_ground =
  [
    ("at the player's feet", (960., 935.), is_some_and (stands 0. 0.));
    ("ahead and right", (1408., 528.), is_some_and (stands 1. 0.6));
    ("beside on the left", (391., 686.), is_some_and (stands 0.4 (-0.5)));
    ("above the horizon", (960., 160.), is_none);
    ("just under the horizon", (960., 240.), is_none);
    ("a little farther under it", (960., 260.), is_some_and __);
  ]

let focal_px = Sv_rules.Camera_focal.full_hd_px

(* {1 On ground that falls 15 degrees ahead of the player} *)

let lowered = Sv_place.Walk_estimate.lowered_tilt

(* The pixel that shows the ground so far ahead of the player and aside, and how
   deep in the view that is. *)
let shown_downhill ahead side =
  let radians = Sv_avoid.Overworld_camera.radians in
  let view = Camera.view ~tilt:lowered and tilt = radians lowered in
  let along = ahead +. view.behind
  and under = view.height +. (ahead *. tan (radians 15.)) in
  let depth = (along *. cos tilt) +. (under *. sin tilt)
  and below = (under *. cos tilt) -. (along *. sin tilt) in
  let px far = focal_px *. far /. depth in
  ((960. +. px side, 540. +. px below), depth)

let downhill_places =
  [ (-0.3, 0.); (0., 0.); (0.5, 0.2); (1.5, -0.4); (3., 1.); (5., 0.) ]

let is_where_it_stands_downhill (ahead, side) =
  let ((u, v) as pixel), depth = shown_downhill ahead side in
  assert_that
    (Camera.on_ground ~downhill:true ~tilt:lowered pixel)
    (is_some_and (stands ahead side));
  (* As tall as a Pokémon of 1.5 m. *)
  let pokemon = sighting (u, v, focal_px *. 0.2 /. depth) in
  assert_that
    (Camera.ground_position ~downhill:true ~tilt:lowered pokemon)
    (stands ahead side)

let downhill_ground _ = List.iter is_where_it_stands_downhill downhill_places

(* Taken for level ground, the same picture shows it at less than half the
   way. *)
let nearer_on_level_ground _ =
  let pixel, _ = shown_downhill 3. 0. in
  assert_that
    (Camera.on_ground ~tilt:lowered pixel)
    (is_some_and
       (field (fun (p : Camera.pokemon) -> p.ahead) (lt (module Float_ord) 1.5)))

(* It looks up from so low that the ground, taken to fall, is over it: even the
   picture's lowest pixel shows no place. *)
let under_the_ground _ =
  let lowest = (960., 1080.) and tilt = -7. in
  assert_that
    (Camera.on_ground ~tilt lowest)
    (is_some_and (field (fun (p : Camera.pokemon) -> p.side) (near 0.)));
  assert_that (Camera.on_ground ~downhill:true ~tilt lowest) is_none

(* Aside by the focal length, and ahead of the player by the camera's place. *)
let so_deep_in_a_column _ =
  let near = float_equal ~epsilon:0.001 in
  let deep depth = Camera.at_depth ~tilt:14. 1660. depth in
  let one = deep 1. and three = deep 3. in
  assert_that one.side (near (700. /. focal_px));
  assert_that three.side (near (3. *. 700. /. focal_px));
  let along = cos (Sv_avoid.Overworld_camera.radians 14.) in
  assert_that (three.ahead -. one.ahead) (near (2. *. along));
  assert_that one.ahead (near (along -. (Camera.view ~tilt:14.).behind))

let () =
  run_test_tt_main
    ("Sv_walk_live.Tilted_camera"
    >::: [
           "level ground" >::: List.map case level_ground;
           "sloping ground" >::: List.map case sloping_ground;
           "downhill ground" >:: downhill_ground;
           "nearer on level ground" >:: nearer_on_level_ground;
           "under the ground" >:: under_the_ground;
           "on the ground" >::: List.map on_the_ground pixels_on_the_ground;
           "so deep in a column" >:: so_deep_in_a_column;
           "the tilt moves the place" >:: the_tilt_moves_the_place;
         ])
