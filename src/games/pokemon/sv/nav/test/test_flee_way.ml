(* The first way after a flee (Sv_nav.Flee_way), from a counted landing at (0, 0)
   with the camera and the walk's direction ahead. *)
open OUnit2
open Matchers
module Room = Sv_nav.Ground_room
module Walk = Sv_rules.Walk_args

let hazard kind points : Sv_rules.Goal_route.hazard =
  {
    id = "it";
    kind;
    points = List.map (fun (x, y) -> { Sv_rules.Goal_route.x; y }) points;
  }

let square kind ~left ~right =
  hazard kind [ (left, 3.); (right, 3.); (right, 4.); (left, 4.); (left, 3.) ]

let straight : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = 5_000;
    jump = false;
    dash = false;
  }

let first ?way_on hazards =
  Sv_nav.Flee_way.first (Room.known hazards) ~course:0.
    { x = 0.; y = 0.; heading = 0. }
    way_on

let sideways check =
  elements_are [ field (fun (m : Walk.stick_move) -> m.x) check ]

let test_the_way_on_where_it_is_free _ =
  assert_that
    (first ~way_on:[ straight ] [])
    (elements_are [ equal_to straight ]);
  assert_that (first [])
    (elements_are
       [ field (fun (m : Walk.stick_move) -> m.hold_ms) (equal_to 6_000) ])

(* The way on is free from the counted landing itself, not from those left. *)
let test_away_from_a_rock_the_landing_may_be_near _ =
  assert_that
    (first ~way_on:[ straight ] [ square Rock ~left:(-4.) ~right:(-0.3) ])
    (sideways (gt (module Float_ord) 0.2));
  assert_that
    (first ~way_on:[ straight ] [ square Drop ~left:0.3 ~right:4. ])
    (sideways (lt (module Float_ord) (-0.2)))

(* A rock rather than a drop, also behind the camera. *)
let test_a_rock_rather_than_a_drop _ =
  let across kind y =
    hazard kind [ (-9., y); (9., y); (9., y -. 0.5); (-9., y -. 0.5); (-9., y) ]
  in
  assert_that
    (first [ across Drop 3.; across Rock (-4.5) ])
    (elements_are
       [ field (fun (m : Walk.stick_move) -> m.y) (lt (module Float_ord) 0.3) ])

let () =
  run_test_tt_main
    ("flee way"
    >::: [
           "free" >:: test_the_way_on_where_it_is_free;
           "a rock" >:: test_away_from_a_rock_the_landing_may_be_near;
           "a drop" >:: test_a_rock_rather_than_a_drop;
         ])
