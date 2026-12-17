open OUnit2
module M = Sv_meadow_sim.Nav_metrics
module G = Sv_meadow_sim.Meadow_geometry

let pt x y : G.vec = { x; y }
let sample x y dt_ms : M.sample = { at = pt x y; dt_ms }

let assert_near ~eps label want got =
  assert_bool
    (Printf.sprintf "%s: want %.4f, got %.4f" label want got)
    (Float.abs (want -. got) <= eps)

let test_straight_full_speed _ =
  let samples =
    List.init 20 (fun i -> sample 0. (float_of_int (i + 1) *. 0.05) 50.)
  in
  let m = M.of_samples ~start:(pt 0. 0.) samples in
  assert_near ~eps:1e-6 "jitter" 0. m.jitter_deg_per_s;
  assert_equal ~printer:string_of_int 0 m.direction_reversals;
  assert_near ~eps:1e-6 "pause_ms" 0. m.pause_ms;
  assert_equal ~printer:string_of_int 0 m.pauses;
  assert_near ~eps:1e-6 "effective_speed" 1. m.effective_speed;
  assert_near ~eps:1e-6 "detour_ratio" 1. m.detour_ratio

let test_pauses_reduce_effective_speed _ =
  (* 500 ms moving north, 500 ms standing still, 500 ms moving north = 1.0 s net in 1.5 s. *)
  let leg1 =
    List.init 10 (fun i -> sample 0. (float_of_int (i + 1) *. 0.05) 50.)
  in
  let pause = List.init 10 (fun _ -> sample 0. 0.5 50.) in
  let leg2 =
    List.init 10 (fun i ->
        sample 0. (0.5 +. (float_of_int (i + 1) *. 0.05)) 50.)
  in
  let m = M.of_samples ~start:(pt 0. 0.) (leg1 @ pause @ leg2) in
  assert_near ~eps:1e-3 "pause_ms" 500. m.pause_ms;
  assert_near ~eps:1e-3 "pause_ratio" (1. /. 3.) m.pause_ratio;
  assert_equal ~printer:string_of_int 1 m.pauses;
  assert_near ~eps:1e-3 "effective_speed" (2. /. 3.) m.effective_speed;
  assert_near ~eps:1e-3 "detour_ratio" 1. m.detour_ratio

let test_zigzag_jitter_and_detour _ =
  (* Alternating +45 deg and -45 deg legs of 0.5 s each: net north = sqrt(2)/2 per s. *)
  let step_45 = 0.05 /. sqrt 2. in
  let rec build acc x y = function
    | [] -> List.rev acc
    | (sx, n) :: rest ->
        let rec steps acc x y k =
          if k = 0 then build acc x y rest
          else
            let x' = x +. (sx *. step_45) and y' = y +. step_45 in
            steps (sample x' y' 50. :: acc) x' y' (k - 1)
        in
        steps acc x y n
  in
  let samples = build [] 0. 0. [ (1., 10); (-1., 10); (1., 10); (-1., 10) ] in
  let m = M.of_samples ~start:(pt 0. 0.) samples in
  assert_bool "high jitter" (m.jitter_deg_per_s > 100.);
  assert_equal ~printer:string_of_int 2 m.direction_reversals;
  assert_near ~eps:1e-3 "detour_ratio" (sqrt 2.) m.detour_ratio;
  assert_near ~eps:1e-3 "effective_speed" (1. /. sqrt 2.) m.effective_speed

let () =
  run_test_tt_main
    ("sv nav metrics"
    >::: [
           "straight full speed" >:: test_straight_full_speed;
           "pauses reduce effective speed"
           >:: test_pauses_reduce_effective_speed;
           "zigzag jitter and detour" >:: test_zigzag_jitter_and_detour;
         ])
