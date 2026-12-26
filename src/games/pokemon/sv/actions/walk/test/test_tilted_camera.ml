(* Sv_walk.Tilted_camera: where a sighting stands on the ground, by the tilt.
   The sightings are made up. *)
open OUnit2
open Matchers
module Camera = Sv_walk.Tilted_camera

(* A box so tall whose feet are at this pixel of the 1920x1080 frame. *)
let sighting (feet_x, feet_y, h) : Sv_readers.Overworld_pokemon.sighting =
  { x = feet_x -. 20.; y = feet_y -. h; w = 40.; h; grass = 0.8 }

let place (p : Camera.pokemon) = (p.ahead, p.side)
let near v = float_equal ~epsilon:0.06 v

let stands ahead side =
  is_some_and (field place (pair (near ahead) (near side)))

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
    Camera.ground_position ~tilt (sighting (960., 550., 150.))
    |> Option.map (fun (p : Camera.pokemon) -> p.ahead)
  in
  assert_that (ahead ~tilt:14.) (is_some_and (near 0.88));
  assert_that (ahead ~tilt:30.) (is_some_and (near 0.46))

let () =
  run_test_tt_main
    ("Sv_walk.Tilted_camera"
    >::: [
           "level ground" >::: List.map case level_ground;
           "sloping ground" >::: List.map case sloping_ground;
           "the tilt moves the place" >:: the_tilt_moves_the_place;
         ])
