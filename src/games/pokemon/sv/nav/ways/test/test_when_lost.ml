(* Sv_ways.When_lost on made-up looks, five a second. *)
open OUnit2
open Matchers
open Made_up_legs
module Lost = Sv_ways.When_lost
module Legs = Sv_rules.Route_legs

let look_ms = 200.
let held = { nothing with gained = Some 1. }
let free = { nothing with gained = Some 15. }

(* The headings given one after the other, each once, over these seconds. *)
let run ?beside ?(from_s = 0.) ?(known = fun _ -> false) ?(wanted = 30.)
    (shown : Shown.t) ~s t =
  let step (t, headings) i =
    let at_ms = (from_s *. 1000.) +. (float_of_int i *. look_ms) in
    let known = known (at_ms /. 1000.) in
    let near =
      Option.map (fun (near : Shown.near) -> { near with at_ms }) shown.near
    in
    let t =
      Lost.look ?beside t { shown with Shown.at_ms; near } ~wanted ~known
    in
    match (Lost.heading t, headings) with
    | heading, last :: _ when heading = last -> (t, headings)
    | heading, _ -> (t, heading :: headings)
  in
  let t, headings =
    List.fold_left step (t, []) (List.init (int_of_float (s *. 5.)) succ)
  in
  (t, List.rev headings)

let headings (_, given) = given
let on_as_before = is_none
let toward deg = is_some_and (float_equal ~epsilon:0.1 deg)

let test_not_while_it_gains_distance _ =
  assert_that
    (headings (run free ~s:100. Lost.start))
    (elements_are [ on_as_before ])

let test_not_before_it_has_run_so_long _ =
  assert_that
    (headings (run held ~s:24. Lost.start))
    (elements_are [ on_as_before ])

(* Back, then to the left, ahead and to the right, then on as before. *)
let test_back_and_all_round _ =
  assert_that
    (headings (run held ~s:40. Lost.start))
    (elements_are
       [
         on_as_before;
         toward (-150.);
         toward (-60.);
         toward 30.;
         toward 120.;
         on_as_before;
       ])

let test_again_if_that_did_not_help _ =
  let out, _ = run held ~s:40. Lost.start in
  assert_that
    (headings (run held ~from_s:40. ~s:18. out))
    (elements_are [ on_as_before ]);
  assert_that
    (headings (run held ~from_s:40. ~s:25. out))
    (elements_are [ on_as_before; toward (-150.) ])

(* A rock may hold him with the landmark in view above it. *)
let test_back_from_a_landmark_in_view _ =
  assert_that
    (headings (run held ~known:(fun _ -> true) ~s:40. Lost.start))
    (elements_are [ on_as_before; toward (-150.); on_as_before ])

let test_the_landmark_ends_the_look_round_only _ =
  let from s_known s = s >= s_known in
  let until known = headings (run held ~known ~s:40. Lost.start) in
  assert_that
    (until (from 26.))
    (elements_are [ on_as_before; toward (-150.); on_as_before ]);
  assert_that
    (until (from 31.))
    (elements_are [ on_as_before; toward (-150.); toward (-60.); on_as_before ])

(* A battle of a minute after 20 s of running. *)
let test_a_battle_is_not_counted _ =
  let before, _ = run held ~s:20. Lost.start in
  assert_that
    (headings (run held ~from_s:80. ~s:4. before))
    (elements_are [ on_as_before ])

(* Ground that ends one second off, on this heading and 10 degrees round it, and
   goes on elsewhere, as the camera sees it when it looks that way. *)
let ends_toward heading found (look : Shown.t) =
  let way i : Sv_ground_shape.Ways_ahead.way =
    let turn = (float_of_int i *. 5.) -. 60. in
    if Float.abs turn <= 10. then { turn; found; at = 1. }
    else { turn; found = Clear; at = 3.5 }
  in
  let near : Shown.near =
    {
      at_ms = look.at_ms;
      camera = heading;
      ways = List.init 25 way;
      grass = 0.;
    }
  in
  { look with near = Some near }

(* The left, where it would look first, is over an edge. *)
let test_no_look_over_an_edge _ =
  let without_the_left found =
    assert_that
      (headings (run (ends_toward (-60.) found held) ~s:40. Lost.start))
      (elements_are
         [ on_as_before; toward (-150.); toward 30.; toward 120.; on_as_before ])
  in
  without_the_left Drop;
  without_the_left Edge

let test_no_look_toward_a_fall_side _ =
  let left_river : Legs.beside = { left = Some River; right = Some Wall } in
  assert_that
    (headings (run ~beside:left_river held ~s:40. Lost.start))
    (elements_are
       [ on_as_before; toward (-165.); toward 30.; toward 120.; on_as_before ]);
  let right_drop : Legs.beside = { left = Some Wall; right = Some Drop } in
  assert_that
    (headings (run ~beside:right_drop held ~s:40. Lost.start))
    (elements_are
       [ on_as_before; toward (-135.); toward (-60.); toward 30.; on_as_before ])

let test_not_back_over_an_edge _ =
  assert_that
    (headings (run (ends_toward (-150.) Drop held) ~s:27. Lost.start))
    (elements_are [ on_as_before; toward (-60.) ])

(* A river on the left and a wall on the right, along the way he is wanted.
   On the way back, left and right only flip once the camera has turned around
   within 90 degrees of the back heading; while still facing forward they stay
   as named so a wall turn does not lunge toward the cliff. *)
let test_what_lies_beside_the_way_out _ =
  let named : Legs.beside = { left = Some River; right = Some Wall } in
  let flipped : Legs.beside = { left = Some Wall; right = Some River } in
  let at_s ?(camera = -150.) s =
    let t, _ = run { held with camera } ~s Lost.start in
    (Lost.runs_as_wanted t, Lost.beside t named)
  in
  let aside = equal_to (false, Legs.nothing_beside) in
  assert_that (at_s 20.) (equal_to (true, named));
  assert_that (at_s ~camera:30. 28.) (equal_to (false, named));
  assert_that (at_s ~camera:(-150.) 28.) (equal_to (false, flipped));
  assert_that (at_s 31.) aside;
  assert_that (at_s 33.) (equal_to (true, named));
  assert_that (at_s 35.) aside

let suite =
  "when_lost"
  >::: [
         "not while it gains distance" >:: test_not_while_it_gains_distance;
         "not before it has run so long" >:: test_not_before_it_has_run_so_long;
         "back and all round" >:: test_back_and_all_round;
         "again if that did not help" >:: test_again_if_that_did_not_help;
         "back from a landmark in view" >:: test_back_from_a_landmark_in_view;
         "the landmark ends the look round only"
         >:: test_the_landmark_ends_the_look_round_only;
         "no look over an edge" >:: test_no_look_over_an_edge;
         "no look toward a fall side" >:: test_no_look_toward_a_fall_side;
         "not back over an edge" >:: test_not_back_over_an_edge;
         "what lies beside the way out" >:: test_what_lies_beside_the_way_out;
         "a battle is not counted" >:: test_a_battle_is_not_counted;
       ]

let () = run_test_tt_main suite
