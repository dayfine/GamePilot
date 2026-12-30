(* Unit tests for the overworld simulator's world physics, actors, and sensor
   noise model. *)
open OUnit2
open Matchers
module W = Sv_overworld_sim.Sim_world
module N = Sv_overworld_sim.Sim_noise

let cmp ~tol expected actual =
  assert_bool
    (Printf.sprintf "expected %.3f, got %.3f" expected actual)
    (Float.abs (expected -. actual) <= tol)

let test_player_walks_and_slides_rock _ =
  let rock : W.hazard =
    {
      id = "rock";
      what = Rock;
      points =
        [
          { x = -1.; y = 1. };
          { x = 1.; y = 1. };
          { x = 1.; y = 2. };
          { x = -1.; y = 2. };
        ];
    }
  in
  let w = W.make ~hazards:[ rock ] [] in
  for _ = 1 to 40 do
    W.step w ~left:(0., 1.) ~right:(0., 0.) ~dt_ms:50.
  done;
  assert_bool "wedged against rock" (w.wedged_ms > 0.);
  assert_bool "did not enter rock" (w.player.y <= 1.01)

let run_up w ~dt_ms ~for_ms =
  for _ = 1 to int_of_float (for_ms /. dt_ms) do
    W.step w ~left:(0., 1.) ~right:(0., 0.) ~dt_ms
  done

(* The wall is 1 s off: against it the player gets on no more. *)
let test_a_wall_stops_getting_on _ =
  let wall : W.hazard =
    {
      id = "w";
      what = Wall;
      points = [ { x = -2.; y = 1. }; { x = 2.; y = 1. } ];
    }
  in
  let w = W.make ~hazards:[ wall ] [] in
  run_up w ~dt_ms:10. ~for_ms:2_000.;
  assert_that w.moved_ms (float_equal ~epsilon:50. 1_000.)

let runs_on surface ~for_ms =
  let w = W.make ~surface [] in
  run_up w ~dt_ms:10. ~for_ms;
  w

(* Its side runs up to the right: the player is led along it. *)
let test_slides_along_solid_ground _ =
  let solid ({ x; y } : W.vec) = if y > 1. +. x then W.Solid else Open in
  let w = runs_on solid ~for_ms:3_000. in
  assert_that w.player.x (gt (module Float_ord) 0.5);
  assert_that w.player.y (le (module Float_ord) (1. +. w.player.x));
  assert_that w.fell is_none

let test_falls_over_an_edge _ =
  let edge ({ y; _ } : W.vec) = if y > 1. then W.Over_an_edge else Open in
  let w = runs_on edge ~for_ms:3_000. in
  assert_that w.fell (equal_to (Some "an edge"));
  assert_that w.player.y (le (module Float_ord) 1.)

(* A friend is where the player was, whatever the length of a step. *)
let test_a_friend_lags_by_time _ =
  let behind dt_ms =
    let friend =
      W.thing
        ~motion:(Trail { lag_ms = 1_000.; side = 0.5 })
        "friend" Companion { x = 0.5; y = -0.5 }
    in
    let w = W.make [ friend ] in
    run_up w ~dt_ms ~for_ms:4_000.;
    w.player.y -. friend.at.y
  in
  assert_that (behind 10.) (float_equal ~epsilon:0.1 1.);
  assert_that (behind 50.) (float_equal ~epsilon:0.1 1.)

let test_charger_notices_and_touches _ =
  let notice : W.notice =
    {
      range = 4.;
      half_cone = 45.;
      around = 1.5;
      charge_speed = 1.2;
      charge_ms = 2000.;
    }
  in
  let charger =
    W.thing ~notice ~facing:180. "girafarig" Herd { x = 0.; y = 2. }
  in
  let w = W.make [ charger ] in
  let touched = ref false in
  for _ = 1 to 60 do
    W.step w ~left:(0., 0.) ~right:(0., 0.) ~dt_ms:50.;
    if Option.is_some (W.touching w) then touched := true
  done;
  assert_bool "charger noticed" (Option.is_some charger.noticed_at);
  assert_bool "charger reached player" !touched

let test_noise_quiet_preserves_blob _ =
  let rng = Random.State.make [| 3 |] in
  let blob : Wire.Blob_find.blob =
    {
      filter = 0;
      x = 500.;
      y = 400.;
      w = 60.;
      h = 80.;
      fill = 0.6;
      stray = None;
      score = None;
      overlap = None;
      ground = Some 0.8;
    }
  in
  match N.blob rng N.quiet blob with
  | None -> assert_failure "quiet noise should not drop blob"
  | Some b -> cmp ~tol:1e-6 blob.x b.x

let () =
  run_test_tt_main
    ("overworld sim world skeleton"
    >::: [
           "player walks and slides rock" >:: test_player_walks_and_slides_rock;
           "a wall stops getting on" >:: test_a_wall_stops_getting_on;
           "slides along solid ground" >:: test_slides_along_solid_ground;
           "falls over an edge" >:: test_falls_over_an_edge;
           "a friend lags by time" >:: test_a_friend_lags_by_time;
           "charger notices and touches" >:: test_charger_notices_and_touches;
           "quiet noise preserves blob" >:: test_noise_quiet_preserves_blob;
         ])
