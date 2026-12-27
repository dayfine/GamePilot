(* Sv_walk_live.Marked_pokemon: made-up marks over made-up boxes, in the picture
   of a camera that looks down by 14 degrees. *)
open OUnit2
open Matchers
module Marked = Sv_walk_live.Marked_pokemon
module Camera = Sv_walk_live.Tilted_camera

type place = Sv_avoid.Overworld_camera.pokemon = { ahead : float; side : float }
[@@deriving test_matcher, show]

type sighting = Sv_readers.Overworld_pokemon.sighting = {
  x : float;
  y : float;
  w : float;
  h : float;
  grass : float;
}
[@@deriving show]

let tilt = 14.
let near v = float_equal ~epsilon:0.001 v
let at (p : place) = match_place ~ahead:(near p.ahead) ~side:(near p.side)

(* Its middle at x 960. *)
let box = { x = 910.; y = 500.; w = 100.; h = 80.; grass = 0.8 }

let alert (x, y) : Sv_readers.Alert_mark.mark =
  { x = x -. 10.; y = y -. 20.; w = 20.; h = 40.; solid = 0.9; ring = 0.9 }

let under middle = Marked.under (alert middle)
let is_box b = is_some_and (equal_to ~printer:show_sighting b)

let an_alert_stands_over_its_head _ =
  assert_that (under (960., 460.) [ box ]) (is_box box);
  assert_that (under (1_034., 460.) [ box ]) (is_box box);
  assert_that (under (886., 460.) [ box ]) (is_box box);
  assert_that (under (1_036., 460.) [ box ]) is_none;
  assert_that (under (884., 460.) [ box ]) is_none

let not_under_the_feet _ =
  assert_that (under (960., 579.) [ box ]) (is_box box);
  assert_that (under (960., 581.) [ box ]) is_none

let the_one_nearest_its_middle _ =
  let beside = { box with x = 960. } in
  assert_that (under (980., 460.) [ beside; box ]) (is_box box);
  assert_that (under (990., 460.) [ box; beside ]) (is_box beside)

let asking ?(w = 38.) ?(h = 44.) (middle, y) : Sv_readers.Curious_mark.mark =
  { x = middle -. (w /. 2.); y; w; h; solid = 0.4; ring = 0.35 }

let under_curious ?w ?h ?(pokemon = []) at =
  Marked.under_curious ~tilt pokemon (asking ?w ?h at)

let nothing_when_one_was_read _ =
  let told at = under_curious ~pokemon:[ box ] at in
  (* Three quarters of the box's width and the mark's own aside. *)
  assert_that (told (1_072., 450.)) is_none;
  assert_that (told (848., 450.)) is_none;
  assert_that (told (1_074., 450.)) (is_some_and __);
  assert_that (told (846., 450.)) (is_some_and __);
  assert_that (told (960., 579.)) is_none;
  assert_that (told (960., 581.)) (is_some_and __)

(* Its feet twice the hook's height under the hook's top. *)
let near_by_its_feet _ =
  let told_by_feet ~from y =
    let feet = Camera.on_ground ~tilt (1_100., y +. 88.) |> Option.get in
    assert_that feet.ahead
      (all_of [ gt (module Float_ord) from; lt (module Float_ord) 2. ]);
    assert_that (under_curious (1_100., y)) (is_some_and (at feet))
  in
  told_by_feet ~from:0. 500.;
  told_by_feet ~from:1.6 344.

(* So deep that the root of its box is 60 pixels at a second of running. *)
let far_by_its_size _ =
  let by_size = Camera.at_depth ~tilt 1_100. 2. in
  let small y = under_curious ~w:20. ~h:45. (1_100., y) in
  assert_that (small 318.) (is_some_and (at by_size));
  assert_that (small 300.) (is_some_and (at by_size));
  assert_that (small 60.) (is_some_and (at by_size))

let () =
  run_test_tt_main
    ("Sv_walk_live.Marked_pokemon"
    >::: [
           "an alert stands over its head" >:: an_alert_stands_over_its_head;
           "not under the feet" >:: not_under_the_feet;
           "the one nearest its middle" >:: the_one_nearest_its_middle;
           "nothing when one was read" >:: nothing_when_one_was_read;
           "near: by its feet" >:: near_by_its_feet;
           "far: by its size" >:: far_by_its_size;
         ])
