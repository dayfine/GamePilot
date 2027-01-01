open OUnit2
open Matchers
module Rock = Sv_ways.Round_rock
module Ways = Sv_ground_shape.Ways_ahead

let is = float_equal ~epsilon:0.01

(* Clear ground all round, but for what these ways meet. *)
let near ?(at_ms = 0.) ?(camera = 0.) ?(grass = 0.) met : Sv_ways.Way_shown.near
    =
  let way turn =
    let found, at =
      List.find_map
        (fun (from, until, found, at) ->
          if turn >= from && turn <= until then Some (found, at) else None)
        met
      |> Option.value ~default:(Ways.Clear, 3.5)
    in
    { Ways.turn; found; at }
  in
  let turns = List.init 25 (fun i -> (float_of_int i *. 5.) -. 60.) in
  { at_ms; camera; grass; ways = List.map way turns }

let rock from until at = (from, until, Ways.Blocked, at)
let drop from until at = (from, until, Ways.Drop, at)
let ahead = rock (-20.) 10. 1.5

let after ?(wanted = 0.) nears =
  let every_200 i (n : Sv_ways.Way_shown.near) =
    { n with at_ms = float_of_int i *. 200. }
  in
  List.mapi every_200 nears
  |> List.fold_left (fun t near -> Rock.look t near ~wanted) Rock.start

let heading ?wanted ?(at_ms = 200.) nears =
  Rock.heading (after ?wanted nears) ~at_ms

let twice near = [ near; near ]
let sets_off_to deg = is_some_and (is deg)

let test_round_it _ =
  assert_that (heading (twice (near [ ahead ]))) (sets_off_to 20.);
  assert_that
    (heading (twice (near ~camera:170. [ ahead ])) ~wanted:170.)
    (sets_off_to (-170.))

let test_three_ways_of_the_five _ =
  assert_that (heading (twice (near [ rock (-20.) 0. 1.5 ]))) (sets_off_to 20.)

let test_nearest_to_the_leg _ =
  let wide = near [ rock (-15.) 15. 1.5 ] in
  assert_that (heading (twice wide) ~wanted:30.) (sets_off_to 30.);
  assert_that (heading (twice wide) ~wanted:(-30.)) (sets_off_to (-30.))

(* One way in from the opening's far side, not into the rock beyond it. *)
let test_not_past_the_opening _ =
  let right = near [ rock (-60.) 10. 1.5; rock 35. 60. 1.5 ] in
  let left = near [ rock (-60.) (-35.) 1.5; rock (-10.) 60. 1.5 ] in
  assert_that (heading (twice right) ~wanted:60.) (sets_off_to 25.);
  assert_that (heading (twice left) ~wanted:(-60.)) (sets_off_to (-25.));
  let furthest = near [ rock (-60.) 10. 1.5 ] in
  assert_that (heading (twice furthest) ~wanted:90.) (sets_off_to 40.)

let goes_on nears _ = assert_that (heading nears) is_none

let goes_on_past =
  [
    ("one picture", [ near [ ahead ] ]);
    ("not in a row", [ near [ ahead ]; near []; near [ ahead ] ]);
    ("further off", twice (near [ rock (-20.) 10. 2.1 ]));
    ("two ways of the five", twice (near [ rock (-20.) (-5.) 1.5 ]));
    ( "every other way",
      twice
        (near
           [
             rock (-60.) 10. 1.5;
             rock 20. 20. 1.5;
             rock 30. 30. 1.5;
             rock 40. 60. 1.5;
           ]) );
    ("not far enough on", twice (near [ ahead; rock (-60.) 60. 2.9 ]));
    ("grass", twice (near ~grass:0.5 [ ahead ]));
    ("no open side", twice (near [ rock (-60.) 60. 1.5 ]));
    ("a narrow gap", twice (near [ rock (-60.) 20. 1.5; rock 35. 60. 1.5 ]));
    ( "nothing seen beside it",
      twice (near [ ahead; (-60., -25., Unseen, 0.); (15., 60., Unseen, 0.) ])
    );
  ]

let test_until_it_is_passed _ =
  let nears = twice (near [ ahead ]) in
  assert_that (heading nears ~at_ms:1_690.) (sets_off_to 20.);
  assert_that (heading nears ~at_ms:1_710.) is_none

(* As far as the furthest rock ahead. *)
let test_until_the_furthest _ =
  let nears = twice (near [ rock (-20.) 0. 1.2; rock 5. 10. 1.8 ]) in
  assert_that (heading nears ~at_ms:1_990.) (sets_off_to 20.);
  assert_that (heading nears ~at_ms:2_010.) is_none

let test_long_apart _ =
  let look t at_ms = Rock.look t (near ~at_ms [ ahead ]) ~wanted:0. in
  let heading at_ms = Rock.heading (look (look Rock.start 0.) at_ms) ~at_ms in
  assert_that (heading 900.) (sets_off_to 20.);
  assert_that (heading 1_100.) is_none

let test_the_same_ground_again _ =
  let one = near [ ahead ] in
  let t = Rock.look Rock.start one ~wanted:0. in
  let t = Rock.look t one ~wanted:0. in
  assert_that (Rock.heading t ~at_ms:0.) is_none

let test_round_a_drop_on_grass _ =
  let cliff = drop (-20.) 10. 1.2 in
  assert_that (heading (twice (near ~grass:1. [ cliff ]))) (sets_off_to 20.);
  assert_that (heading (twice (near ~grass:1. [ drop (-20.) 10. 2.0 ]))) is_none;
  assert_that
    (heading (twice (near [ ahead; drop (-60.) (-15.) 3.5; drop 15. 60. 3.5 ])))
    is_none

let suite =
  "round a rock"
  >::: [
         "round it" >:: test_round_it;
         "round a drop on grass" >:: test_round_a_drop_on_grass;
         "three ways of the five" >:: test_three_ways_of_the_five;
         "the side nearest to the leg" >:: test_nearest_to_the_leg;
         "not past the opening" >:: test_not_past_the_opening;
         "until the furthest is passed" >:: test_until_the_furthest;
         "two grounds long apart" >:: test_long_apart;
         "goes on"
         >::: List.map (fun (why, nears) -> why >:: goes_on nears) goes_on_past;
         "until it is passed" >:: test_until_it_is_passed;
         "the same ground again" >:: test_the_same_ground_again;
       ]

let () = run_test_tt_main suite
