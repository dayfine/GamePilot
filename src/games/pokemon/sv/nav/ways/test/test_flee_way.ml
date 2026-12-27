(* The first way after a flee (Sv_ways.Flee_way), from a counted landing at (0, 0)
   with the camera and the walk's direction ahead. *)
open OUnit2
open Matchers
module Room = Sv_ways.Ground_room
module Path = Sv_ways.Planned_path

type path = Path.t = {
  from : Sv_motion.Goal_walk.pose;
  points : Sv_rules.Goal_route.point list;
  camera : Path.camera;
  ending : Path.ending;
}
[@@deriving test_matcher]

let hazard kind points : Sv_rules.Goal_route.hazard =
  {
    id = "it";
    kind;
    points = List.map (fun (x, y) -> { Sv_rules.Goal_route.x; y }) points;
  }

let square kind ~left ~right =
  hazard kind [ (left, 3.); (right, 3.); (right, 4.); (left, 4.); (left, 3.) ]

let landing : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. }

let straight : Path.t =
  {
    from = landing;
    points = [ { x = 0.; y = 5. } ];
    camera = Turns;
    ending = Last_point;
  }

(* As far off as the counted landing is. *)
let off : Sv_ways.Flee_way.off =
  { usually = [ 0.; 0.53; 1.05 ]; rarely = [ 2.; 3.6 ] }

let first ?way_on ?(course = 0.) ?(off = off) hazards =
  Sv_ways.Flee_way.first (Room.known hazards) ~off ~runs:Straight_runs.runs
    ~course landing way_on

(* Its one point, as a direction. *)
let sideways check =
  match_path ~from:__ ~ending:__ ~camera:(equal_to Path.Stays)
    ~points:
      (elements_are
         [ field (Sv_rules.Goal_route.bearing { x = 0.; y = 0. }) check ])

let test_the_way_on_where_it_is_free _ =
  assert_that (first ~way_on:straight []) (equal_to straight);
  assert_that (first [])
    (field (fun path -> path.ending) (equal_to (Path.After_ms 6_000)))

(* The way on is free from the counted landing itself, not from those left. *)
let test_away_from_a_rock_the_landing_may_be_near _ =
  assert_that
    (first ~way_on:straight [ square Rock ~left:(-4.) ~right:(-0.3) ])
    (sideways (gt (module Float_ord) 10.));
  assert_that
    (first ~way_on:straight [ square Drop ~left:0.3 ~right:4. ])
    (sideways (lt (module Float_ord) (-10.)))

let test_straight_past_it_from_a_landing_known_well _ =
  assert_that
    (first ~way_on:straight
       ~off:{ usually = [ 0. ]; rarely = [ 0. ] }
       [ square Rock ~left:(-4.) ~right:(-0.3) ])
    (equal_to straight)

(* The camera shows no way further aside than 60. *)
let test_where_the_camera_looks _ =
  assert_that (first ~course:90. []) (sideways (float_equal ~epsilon:0.01 60.))

(* A rock rather than a drop, also behind the camera. *)
let test_a_rock_rather_than_a_drop _ =
  let across kind y =
    hazard kind [ (-9., y); (9., y); (9., y -. 0.5); (-9., y -. 0.5); (-9., y) ]
  in
  assert_that
    (first [ across Drop 3.; across Rock (-4.5) ])
    (sideways (field Float.abs (gt (module Float_ord) 70.)))

(* A place comes before the walk is at the far one. *)
let test_from_the_nearer_of_two_rocks _ =
  let across y ~left ~right =
    hazard Rock
      [ (left, y); (right, y); (right, y +. 0.5); (left, y +. 0.5); (left, y) ]
  in
  let near = across 1.6 ~left:(-2.) ~right:0.4 in
  let far = across 3. ~left:0.5 ~right:9. in
  assert_that
    (first ~way_on:straight [ near; far ])
    (sideways (gt (module Float_ord) 10.))

(* The way on would go over the drop, and starts too near to turn to. *)
let test_a_way_that_cannot_be_run_is_left_out _ =
  let near =
    { straight with points = [ { x = 0.; y = 1. }; { x = 0.; y = 5. } ] }
  in
  let drop = hazard Drop [ (-9., 3.); (9., 3.) ] in
  assert_that
    (first ~way_on:near [ drop ])
    (sideways (field Float.abs (gt (module Float_ord) 60.)));
  assert_that
    (Sv_ways.Flee_way.first Room.open_ground ~off
       ~runs:(fun _ -> None)
       ~course:90. landing (Some near))
    (sideways (float_equal 0.))

let () =
  run_test_tt_main
    ("flee way"
    >::: [
           "free" >:: test_the_way_on_where_it_is_free;
           "a rock" >:: test_away_from_a_rock_the_landing_may_be_near;
           "a landing known well"
           >:: test_straight_past_it_from_a_landing_known_well;
           "the camera" >:: test_where_the_camera_looks;
           "a drop" >:: test_a_rock_rather_than_a_drop;
           "the nearer rock" >:: test_from_the_nearer_of_two_rocks;
           "not to be run" >:: test_a_way_that_cannot_be_run_is_left_out;
         ])
