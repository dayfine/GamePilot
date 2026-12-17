(* The plane's hazards in a straight's frame (Sv_walk.Plane_hazards) and the
   room a heading keeps from them; and a dodge that will not turn into a rim
   (Sv_walk.Pokemon_dodge). *)
open OUnit2
module H = Sv_walk.Plane_hazards
module R = Sv_rules.Goal_route

(* A rim running north 2 s east of the start. *)
let rim : R.hazard =
  {
    id = "rim";
    kind = Drop;
    points = [ { x = 2.; y = -5. }; { x = 2.; y = 20. } ];
  }

let from = { R.x = 0.; y = 0. }

let cmp =
  assert_equal ~printer:string_of_float ~cmp:(fun a b ->
      Float.abs (a -. b) < 1e-6)

(* Facing north, the rim is 2 s to the right; facing east, 2 s ahead. *)
let test_frame _ =
  let north = H.in_frame [ rim ] ~from ~heading:0. in
  cmp 2. (H.distance north ~at:(0., 0.));
  cmp 1. (H.distance north ~at:(0., 1.));
  let east = H.in_frame [ rim ] ~from ~heading:90. in
  cmp 1. (H.distance east ~at:(1., 0.));
  cmp 2. (H.distance east ~at:(0., 5.))

(* Along the rim keeps its room; toward it, within 2 s, it does not; away it
   does. *)
let test_margin _ =
  let h = H.in_frame [ rim ] ~from ~heading:0. in
  let m deg = H.margin h ~at:(0., 0.) ~heading:deg ~horizon:2. in
  assert_bool "along" (m 0. >= 0.);
  assert_bool "toward" (m 60. < 0.);
  assert_bool "away" (m (-60.) >= 0.);
  (* Within 1 s, coming no nearer is enough. *)
  let near deg = H.margin h ~at:(0., 1.5) ~heading:deg ~horizon:2. in
  assert_bool "parallel within 1 s" (near 0. >= 0.);
  assert_bool "nearer within 1 s" (near 10. < 0.);
  (* The walk's doubt widens a drop's room. *)
  let doubt = H.in_frame ~slack:1. [ rim ] ~from ~heading:0. in
  assert_bool "toward, with doubt"
    (H.margin doubt ~at:(0., 0.) ~heading:30. ~horizon:2. < 0.)

(* A rock's outline is closed: its last edge counts. *)
let test_rock_closed _ =
  let rock : R.hazard =
    {
      id = "rock";
      kind = Rock;
      points =
        [
          { x = -1.; y = 5. };
          { x = 1.; y = 5. };
          { x = 1.; y = 7. };
          { x = -1.; y = 7. };
        ];
    }
  in
  let h = H.in_frame [ rock ] ~from ~heading:0. in
  cmp 0.5 (H.distance h ~at:(6., -1.5))

(* A dodge on the line turns toward a rim 2 s off only as far as keeps 1 s
   from it over the next 2 s: 30 degrees, not the 45 asked. *)
let test_dodge_refuses_rim _ =
  let h = H.in_frame [ rim ] ~from ~heading:0. in
  let d =
    Sv_walk.Pokemon_dodge.on_path ~hazards:h
      (Sv_walk.Recorded_path.straight ~length:10.)
  in
  let turned = Sv_walk.Pokemon_dodge.clear_of_ground d 45. in
  assert_bool (Printf.sprintf "turned %.0f" turned) (turned <= 30.)

let () =
  run_test_tt_main
    ("plane hazards"
    >::: [
           "in a straight's frame" >:: test_frame;
           "room a heading keeps" >:: test_margin;
           "a rock's outline closed" >:: test_rock_closed;
           "a dodge will not turn into a rim" >:: test_dodge_refuses_rim;
         ])
