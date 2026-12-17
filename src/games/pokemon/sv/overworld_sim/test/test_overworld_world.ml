(* Unit tests for the overworld simulator's world physics, actors, and sensor
   noise model. *)
open OUnit2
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
  let w =
    W.make
      ~herd_colour:(fun _ -> 1.)
      ~rng:(Random.State.make [| 1 |])
      ~hazards:[ rock ] []
  in
  for _ = 1 to 40 do
    W.step w ~left:(0., 1.) ~right:(0., 0.) ~dt_ms:50.
  done;
  assert_bool "wedged against rock" (w.wedged_ms > 0.);
  assert_bool "did not enter rock" (w.player.y <= 1.01)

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
  let w =
    W.make
      ~herd_colour:(fun _ -> 1.)
      ~rng:(Random.State.make [| 2 |])
      ~hazards:[] [ charger ]
  in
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
           "charger notices and touches" >:: test_charger_notices_and_touches;
           "quiet noise preserves blob" >:: test_noise_quiet_preserves_blob;
         ])
