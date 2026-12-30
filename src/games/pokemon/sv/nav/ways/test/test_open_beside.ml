open OUnit2
open Matchers
module Open = Sv_ways.Open_beside
module Ways = Sv_ground_shape.Ways_ahead
module Legs = Sv_rules.Route_legs

let river_and_wall : Legs.beside = { left = Some River; right = Some Wall }

(* Rock close by all round, but for ways from one turn to another. *)
let ground ?(found = Ways.Clear) ?(at = 3.5) ?(camera = 0.) (from, until) at_ms
    : Sv_ways.Way_shown.near =
  let way i : Ways.way =
    let turn = (float_of_int i *. 5.) -. 60. in
    if turn >= from && turn <= until then { turn; found; at }
    else { turn; found = Blocked; at = 0.9 }
  in
  { at_ms; camera; ways = List.init 25 way; grass = 0. }

let after nears =
  let look t near = Open.look t { Made_up_legs.nothing with near } in
  List.fold_left look Open.start nears

let beside ?(at_ms = 0.) ?(named = river_and_wall) nears =
  Open.without (after nears) ~at_ms named

let is_as (named : Legs.beside) = equal_to named
let no_wall : Legs.beside = { left = Some River; right = None }

let test_open_on_the_walls_side _ =
  assert_that (beside [ Some (ground (30., 60.) 0.) ]) (is_as no_wall);
  assert_that (beside [ Some (ground (50., 60.) 0.) ]) (is_as no_wall);
  assert_that (beside [ Some (ground (30., 40.) 0.) ]) (is_as no_wall);
  assert_that (beside [ Some (ground ~at:2. (30., 60.) 0.) ]) (is_as no_wall)

(* The ground goes on as far as the rock or the edge. *)
let test_open_as_far_as _ =
  let ends found = beside [ Some (ground ~found ~at:2.5 (30., 60.) 0.) ] in
  assert_that (ends Blocked) (is_as no_wall);
  assert_that (ends Drop) (is_as no_wall)

let stays =
  [
    ("no ground", [ None ]);
    ("two ways", [ Some (ground (55., 60.) 0.) ]);
    ("open ahead", [ Some (ground (-60., 25.) 0.) ]);
    ("two ways and one nearer ahead", [ Some (ground (25., 35.) 0.) ]);
    ("open on the other side", [ Some (ground (-60., -30.) 0.) ]);
    ("rock a little further off", [ Some (ground ~at:1.9 (30., 60.) 0.) ]);
    ("not seen", [ Some (ground ~found:Unseen ~at:0. (30., 60.) 0.) ]);
    ( "rock there since",
      [ Some (ground (30., 60.) 0.); Some (ground (-60., -30.) 200.) ] );
  ]

let test_stays nears _ = assert_that (beside nears) (is_as river_and_wall)

let test_held_up_since _ =
  let all_unseen = ground ~found:Unseen ~at:0. (-60., 60.) 3_000. in
  let nears = [ Some (ground (30., 60.) 0.); Some all_unseen; None ] in
  assert_that (beside nears ~at_ms:3_900.) (is_as no_wall);
  assert_that (beside nears ~at_ms:4_100.) (is_as river_and_wall)

(* With the camera at [now], what was seen with it at [camera]. *)
let turned ?camera ~now seen =
  let look = { Made_up_legs.nothing with camera = now } in
  let t = Open.look (after [ Some (ground ?camera seen 0.) ]) look in
  Open.without t ~at_ms:0. river_and_wall

(* Turned 90 degrees left, what was ahead is on the right. The last ground is
   65 degrees and more to the right. *)
let test_the_camera_turned _ =
  assert_that (turned ~now:(-90.) (-60., -30.)) (is_as no_wall);
  assert_that (turned ~now:(-90.) (30., 60.)) (is_as river_and_wall);
  assert_that (turned ~now:(-15.) (50., 60.)) (is_as river_and_wall);
  assert_that (turned ~now:(-5.) (50., 60.)) (is_as river_and_wall)

(* From 170 to -170 it turned 20 degrees right. *)
let test_the_camera_turned_past_180 _ =
  assert_that (turned ~camera:170. ~now:(-170.) (50., 60.)) (is_as no_wall);
  assert_that
    (turned ~camera:170. ~now:(-170.) (30., 40.))
    (is_as river_and_wall)

let test_each_side _ =
  let named : Legs.beside = { left = Some Wall; right = Some Wall } in
  let left_open = [ Some (ground (-60., -30.) 0.) ] in
  assert_that (beside left_open ~named)
    (is_as { left = None; right = Some Wall })

let test_only_a_wall _ =
  let named : Legs.beside = { left = Some River; right = Some Drop } in
  assert_that (beside [ Some (ground (-60., 60.) 0.) ] ~named) (is_as named)

let suite =
  "a wall that is not close"
  >::: [
         "open on the wall's side" >:: test_open_on_the_walls_side;
         "open as far as a rock or an edge" >:: test_open_as_far_as;
         "the wall stays"
         >::: List.map (fun (why, nears) -> why >:: test_stays nears) stays;
         "held up since" >:: test_held_up_since;
         "the camera turned" >:: test_the_camera_turned;
         "the camera turned past 180" >:: test_the_camera_turned_past_180;
         "each side" >:: test_each_side;
         "only a wall" >:: test_only_a_wall;
       ]

let () = run_test_tt_main suite
