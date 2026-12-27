(* The simulator's own camera, held against what the walk counts and reads by:
   {!Sv_motion.Motion}'s count of the right stick and {!Sv_walk_live.Tilted_camera}'s
   way back from a body in the picture to the ground. *)

open OUnit2
open Matchers
module World = Sv_overworld_sim.Sim_world
module Camera = Sv_overworld_sim.Sim_camera
module Motion = Sv_motion.Motion
module Tilted = Sv_walk_live.Tilted_camera

let frame_ms = 10.

let stepped ?tilt ~right ms =
  let w = World.make ?tilt [] in
  for _ = 1 to ms / int_of_float frame_ms do
    World.step w ~left:(0., 1.) ~right ~dt_ms:frame_ms
  done;
  w

let held right hold_ms : Sv_rules.Walk_args.stick_move list =
  [
    { x = 0.; y = 1.; right_stick = right; hold_ms; jump = false; dash = false };
  ]

let whole : Motion.span = { from_ms = 0.; until_ms = Float.infinity }

let it_turns_as_counted _ =
  List.iter
    (fun (side, ms) ->
      let right = (side, 0.) in
      assert_that (stepped ~right ms).camera.heading
        (float_equal ~epsilon:1.
           (Motion.turned Motion.on_foot (held right ms) whole)))
    [ (0.35, 400); (-0.35, 400); (1., 500); (-1., 1_000) ]

let it_tilts_as_counted _ =
  List.iter
    (fun (tilt, up, ms) ->
      let right = (0., up) in
      let counted = Motion.tilted Motion.on_foot (held right ms) whole ~tilt in
      assert_that (stepped ~tilt ~right ms).camera.tilt
        (float_equal ~epsilon:1. (tilt +. counted)))
    [ (36., 1., 100); (24., 1., 200); (24., -1., 200); (20., 0.35, 300) ]

let it_stops _ =
  let tilt up = (stepped ~right:(0., up) 5_000).camera.tilt in
  assert_that (tilt 1.) (float_equal (-10.));
  assert_that (tilt (-1.)) (float_equal 43.)

(* A body is read back to where it stands. *)
let a_body_is_where_it_stands _ =
  List.iter
    (fun (tilt, side, ahead) ->
      let camera : Camera.t = { heading = 90.; tilt } in
      let { Tilted.behind; height; _ } = Tilted.view ~tilt in
      let player : World.vec = { x = 3.; y = 5. } in
      let at : World.vec = { x = 3. +. ahead; y = 5. -. side } in
      let read ({ left; top; w; h } : Camera.box) =
        Tilted.ground_position ~tilt { x = left; y = top; w; h; grass = 1. }
      in
      let shown =
        Camera.shown camera { behind; height } ~player ~at (World.size Herd)
      in
      assert_that
        (Option.map
           (fun box ->
             let ({ ahead; side } : Tilted.pokemon) = read box in
             (ahead, side))
           shown)
        (is_some_and
           (pair
              (float_equal ~epsilon:0.01 ahead)
              (float_equal ~epsilon:0.01 side))))
    [ (12., 0.4, 3.); (24., -0.3, 2.); (24., 0., 4.); (36., 0.2, 1.) ]

let behind_it_nothing_shows _ =
  let at : World.vec = { x = 0.; y = -3. } in
  assert_that
    (Camera.shown
       { heading = 0.; tilt = 24. }
       { behind = 0.7; height = 0.6 }
       ~player:{ x = 0.; y = 0. } ~at (World.size Herd))
    is_none

(* The camera at its lowest, over a player at the origin. *)
let from_above ~right ~ahead =
  let tilt = 43. in
  let { Tilted.behind; height; _ } = Tilted.view ~tilt in
  Camera.shown { heading = 0.; tilt } { behind; height }
    ~player:{ x = 0.; y = 0. } ~at:{ x = right; y = ahead } (World.size Herd)

let past_an_edge_nothing_shows _ =
  assert_that (from_above ~right:0. ~ahead:0.5) (not_ is_none);
  List.iter
    (fun (right, ahead) -> assert_that (from_above ~right ~ahead) is_none)
    [ (0., 2.5); (0., 4.); (0., -0.5); (1.5, 0.5); (-1.5, 0.5) ]

(* {1 The world round it} *)

let comes_at ms =
  let motion = World.Home { from_ms = ms; until_ms = infinity; speed = 0.5 } in
  World.thing ~motion "comer" Herd { x = 0.; y = 4. }

(* The left stick runs the player along the view, whichever way it looks. *)
let it_runs_where_the_camera_looks _ =
  let (gone : World.vec) =
    World.run ~heading:90. ~left:(0., 1.) ~dt_ms:1_000.
  in
  assert_that gone.x (float_equal ~epsilon:0.001 1.);
  assert_that gone.y (float_equal ~epsilon:0.001 0.)

let its_foot_is_behind_the_player _ =
  let foot =
    Camera.foot
      { heading = 90.; tilt = 24. }
      ~behind:0.7 ~player:{ x = 3.; y = 5. }
  in
  assert_that foot.x (float_equal ~epsilon:0.001 2.3);
  assert_that foot.y (float_equal ~epsilon:0.001 5.)

let the_horizon_drops_as_it_looks_up _ =
  let row tilt = Camera.horizon_row { heading = 0.; tilt } in
  assert_that (row 0.) (float_equal ~epsilon:0.5 540.);
  assert_that (row 24.) (lt (module Float_ord) 0.5)

let held_it_only_turns _ =
  let thing = comes_at 0. in
  let w = World.make [ thing ] in
  for _ = 1 to 50 do
    World.hold w ~right:(0.5, 0.) ~dt_ms:frame_ms
  done;
  assert_that w.t_ms (float_equal ~epsilon:0.01 500.);
  assert_that (World.distance w.player { x = 0.; y = 0. }) (float_equal 0.);
  assert_that thing.at.y (float_equal 4.);
  assert_that w.camera.heading (gt (module Float_ord) 10.)

let one_comes_from_its_time_on _ =
  let thing = comes_at 1_000. in
  let w = World.make [ thing ] in
  let for_s () =
    for _ = 1 to 99 do
      World.step w ~left:(0., 0.) ~right:(0., 0.) ~dt_ms:frame_ms
    done
  in
  for_s ();
  assert_that thing.at.y (float_equal 4.);
  for_s ();
  assert_that thing.at.y (float_equal ~epsilon:0.02 3.51)

let () =
  run_test_tt_main
    ("overworld camera"
    >::: [
           "it turns as counted" >:: it_turns_as_counted;
           "it tilts as counted" >:: it_tilts_as_counted;
           "it stops" >:: it_stops;
           "a body is where it stands" >:: a_body_is_where_it_stands;
           "behind it nothing shows" >:: behind_it_nothing_shows;
           "past an edge nothing shows" >:: past_an_edge_nothing_shows;
           "it runs where the camera looks" >:: it_runs_where_the_camera_looks;
           "its foot is behind the player" >:: its_foot_is_behind_the_player;
           "the horizon drops as it looks up"
           >:: the_horizon_drops_as_it_looks_up;
           "held, it only turns" >:: held_it_only_turns;
           "one comes from its time on" >:: one_comes_from_its_time_on;
         ])
