(* Unit tests for Landmark_fix, Goal_approach, and Goal_walk state machines. *)
open OUnit2
module R = Sv_rules.Goal_route
module G = Sv_rules.Keyframe_gate
module Fix = Sv_nav.Landmark_fix
module Approach = Sv_nav.Goal_approach
module Walk = Sv_nav.Goal_walk

let cmp ~tol expected actual =
  assert_bool
    (Printf.sprintf "expected %.3f, got %.3f" expected actual)
    (Float.abs (expected -. actual) <= tol)

let failure code detail = Engine_run.Failure.cause code detail

let test_landmark_fix_triangulates _ =
  let true_x = -15. and true_y = 14. and true_heading = -45. in
  let lms =
    [ { R.x = -35.; y = 42. }; { R.x = 5.; y = 25. }; { R.x = -38.; y = -17. } ]
  in
  let bearings =
    List.map
      (fun at ->
        let world_deg = R.bearing { x = true_x; y = true_y } at in
        let deg = R.wrap (world_deg -. true_heading) in
        { Fix.at; deg; sd = 3.; range = None })
      lms
  in
  match Fix.solve ~prior:{ x = -12.; y = 11. } ~radius:8. bearings with
  | None -> assert_failure "expected a fix"
  | Some f ->
      cmp ~tol:0.5 true_x f.x;
      cmp ~tol:0.5 true_y f.y;
      cmp ~tol:2.0 true_heading f.heading

let test_landmark_fix_rejects_high_rms _ =
  (* Two landmarks placed right next to each other with opposite bearings
     cannot agree at any pose near prior: RMS exceeds 25 deg and solve refuses. *)
  let bs =
    [
      { Fix.at = { R.x = 0.; y = 30. }; deg = 0.; sd = 2.; range = None };
      { Fix.at = { R.x = 0.5; y = 30. }; deg = 120.; sd = 2.; range = None };
    ]
  in
  assert_equal None (Fix.solve ~prior:{ x = 0.; y = 0. } ~radius:4. bs)

let test_landmark_fix_front_cone_and_heading_only _ =
  let lm : R.landmark =
    {
      id = "big-tree";
      at = { R.x = -20.; y = 20. };
      error = 1.;
      at_deg = 0.;
      range_s = None;
      range_sd = None;
      reference =
        { image = "tree.png"; min_inliers = 15; scale = None; yaw_deg = None };
    }
  in
  let run_scan ?heading_prior () =
    let angle = ref 0. and reads = ref 0 in
    let steps : Fix.game_steps =
      {
        turn = (fun ~deg -> angle := !angle +. deg);
        read =
          (fun () ->
            incr reads;
            if Float.abs (R.wrap (!angle -. 0.)) <= 35. then
              [
                {
                  Fix.landmark = lm;
                  bearing_deg = R.wrap (-. !angle);
                  range_s = None;
                };
              ]
            else []);
        log = ignore;
      }
    in
    let fix =
      Fix.look_round ?heading_prior steps ~prior:{ x = 0.; y = 0. } ~radius:4.
    in
    (!reads, R.wrap !angle, fix)
  in
  (* Known heading prior scans only the 3 forward-cone headings and returns to 0. *)
  let reads_front, end_front, fix_front = run_scan ~heading_prior:(0., 8.) () in
  assert_equal ~printer:string_of_int 3 reads_front;
  cmp ~tol:0.5 0. end_front;
  assert_equal None fix_front;
  (* Unknown heading scans all 12 headings and falls back to 1-landmark heading. *)
  let reads_full, end_full, fix_full = run_scan () in
  assert_equal ~printer:string_of_int 12 reads_full;
  cmp ~tol:0.5 0. end_full;
  match fix_full with
  | None -> assert_failure "expected single-landmark heading-only fix"
  | Some f ->
      assert_equal ~printer:string_of_int 1 f.landmarks;
      cmp ~tol:1.0 (-45.) f.heading

let test_goal_approach_gate_already_holds _ =
  let ref_pic : G.reference =
    { image = "spot.png"; min_inliers = 20; scale = None; yaw_deg = None }
  in
  let approach : R.approach =
    {
      look = [ ref_pic ];
      gate = { references = [ ref_pic ]; frames = 1 };
      walk_in_ms = 2000;
    }
  in
  let turns = ref 0 and steps = ref 0 in
  let fake_game_steps : Approach.game_steps =
    {
      read_hits = (fun () -> Some []);
      read_gate =
        (fun () ->
          Some [ { G.inliers = 35; dx = 0.; dy = 0.; scale = 1.; rot = 0. } ]);
      turn = (fun ~deg:_ -> incr turns);
      walk_in =
        (fun ~hold_ms:_ ->
          incr steps;
          Ok Approach.Stepped);
      failed = failure;
      log = ignore;
    }
  in
  match Approach.run fake_game_steps approach with
  | Error e -> assert_failure ("approach failed: " ^ e.detail)
  | Ok () ->
      assert_equal ~printer:string_of_int 0 !turns;
      assert_equal ~printer:string_of_int 0 !steps

let test_goal_approach_front_left_scan_and_recenter _ =
  let ref_pic : G.reference =
    { image = "spot.png"; min_inliers = 20; scale = None; yaw_deg = None }
  in
  let approach : R.approach =
    {
      look = [ ref_pic ];
      gate = { references = [ ref_pic ]; frames = 1 };
      walk_in_ms = 4000;
    }
  in
  let angle = ref 0. and steps = ref 0 and turns = ref [] in
  let fake_game_steps : Approach.game_steps =
    {
      read_hits =
        (fun () ->
          let hit =
            if !steps = 3 then
              { G.inliers = 30; dx = 0.15; dy = 0.; scale = 1.; rot = 0. }
            else if Float.abs (!angle +. 60.) <= 1. then
              { G.inliers = 30; dx = 0.; dy = 0.; scale = 1.; rot = 0. }
            else { G.inliers = 0; dx = 0.; dy = 0.; scale = 1.; rot = 0. }
          in
          Some [ hit ]);
      read_gate =
        (fun () ->
          let inliers = if !steps >= 4 then 35 else 5 in
          Some [ { G.inliers; dx = 0.; dy = 0.; scale = 1.; rot = 0. } ]);
      turn =
        (fun ~deg ->
          turns := deg :: !turns;
          angle := !angle +. deg);
      walk_in =
        (fun ~hold_ms:_ ->
          incr steps;
          Ok Approach.Stepped);
      failed = failure;
      log = ignore;
    }
  in
  match Approach.run fake_game_steps approach with
  | Error e -> assert_failure ("approach failed: " ^ e.detail)
  | Ok () ->
      (* Front-left scan reaches -60 deg in two -30 deg turns, then recenters
         once after 3 pulses. *)
      let order = List.rev !turns in
      assert_equal ~printer:string_of_int 3 (List.length order);
      cmp ~tol:0.1 (-30.) (List.nth order 0);
      cmp ~tol:0.1 (-30.) (List.nth order 1);
      assert_bool "recentered after 3 pulses" (Float.abs (List.nth order 2) > 5.)

let test_goal_approach_relooks_after_flee _ =
  let ref_pic : G.reference =
    { image = "tree.png"; min_inliers = 20; scale = None; yaw_deg = None }
  in
  let approach : R.approach =
    {
      look = [ ref_pic ];
      gate = { references = [ ref_pic ]; frames = 1 };
      walk_in_ms = 2000;
    }
  in
  let looks = ref 0 and steps = ref 0 and turns = ref 0 in
  let fake_game_steps : Approach.game_steps =
    {
      read_hits =
        (fun () ->
          incr looks;
          Some [ { G.inliers = 40; dx = 0.05; dy = 0.; scale = 1.; rot = 0. } ]);
      read_gate =
        (fun () ->
          let inliers = if !steps >= 2 then 40 else 5 in
          Some [ { G.inliers; dx = 0.; dy = 0.; scale = 1.; rot = 0. } ]);
      turn = (fun ~deg:_ -> incr turns);
      walk_in =
        (fun ~hold_ms:_ ->
          incr steps;
          Ok (if !steps = 1 then Approach.Fled else Approach.Stepped));
      failed = failure;
      log = ignore;
    }
  in
  match Approach.run fake_game_steps approach with
  | Error e -> assert_failure ("approach failed: " ^ e.detail)
  | Ok () ->
      assert_equal ~printer:string_of_int 2 !looks;
      assert_equal ~printer:string_of_int 2 !steps

let test_goal_walk_recovers_after_flee _ =
  let route : R.t =
    {
      from = { x = 0.; y = 0. };
      from_heading = 0.;
      via = [ { x = 0.; y = 5. } ];
      goal = { x = -5.; y = 5. };
      within = 1.5;
      landmarks = [];
      approach = None;
      hazards = [];
    }
  in
  let legs = ref 0 and fixes = ref 0 and approached = ref false in
  let fake_game_steps : Walk.game_steps =
    {
      turn_camera = (fun ~deg:_ -> ());
      run_straight =
        (fun _ ->
          incr legs;
          if !legs = 1 then Ok (Walk.Fled { ran_ms = 2500. })
          else Ok (Walk.Ran_out None));
      fix_place =
        (fun ~heading_prior:_ ~prior ~radius:_ ->
          incr fixes;
          Some
            {
              Fix.x = prior.x;
              y = prior.y;
              heading = 180.;
              rms_deg = 1.;
              landmarks = 2;
            });
      approach =
        (fun _ ->
          approached := true;
          Ok ());
      failed = failure;
      log = ignore;
    }
  in
  match Walk.run fake_game_steps route with
  | Error e -> assert_failure ("goal walk failed: " ^ e.detail)
  | Ok pose ->
      (* 1 fix after flee + 1 recheck before the final leg *)
      assert_equal ~printer:string_of_int 2 !fixes;
      assert_bool "ran approach" !approached;
      cmp ~tol:0.2 (-5.) pose.x;
      cmp ~tol:0.2 5. pose.y

let test_goal_walk_stop_gate_on_final_two_legs _ =
  let ref_pic : G.reference =
    { image = "spot.png"; min_inliers = 20; scale = None; yaw_deg = None }
  in
  let approach : R.approach =
    {
      look = [ ref_pic ];
      gate = { references = [ ref_pic ]; frames = 2 };
      walk_in_ms = 3000;
    }
  in
  let route : R.t =
    {
      from = { x = 0.; y = 0. };
      from_heading = 0.;
      via = [ { x = 0.; y = 5. }; { x = 0.; y = 10. } ];
      goal = { x = -5.; y = 10. };
      within = 1.0;
      landmarks = [];
      approach = Some approach;
      hazards = [];
    }
  in
  let gates = ref [] and approached = ref false in
  let fake_game_steps : Walk.game_steps =
    {
      turn_camera = (fun ~deg:_ -> ());
      run_straight =
        (fun (s : Walk.straight) ->
          gates := Option.is_some s.stop_gate :: !gates;
          if List.length !gates = 3 then Ok Walk.Stopped
          else Ok (Walk.Ran_out None));
      fix_place = (fun ~heading_prior:_ ~prior:_ ~radius:_ -> None);
      approach =
        (fun _ ->
          approached := true;
          Ok ());
      failed = failure;
      log = ignore;
    }
  in
  match Walk.run fake_game_steps route with
  | Error e -> assert_failure ("goal walk failed: " ^ e.detail)
  | Ok _ ->
      assert_equal [ false; true; true ] (List.rev !gates);
      assert_bool "handed off to approach after stop_gate" !approached

let () =
  run_test_tt_main
    ("goal walk"
    >::: [
           "landmark fix triangulates" >:: test_landmark_fix_triangulates;
           "landmark fix rejects high rms"
           >:: test_landmark_fix_rejects_high_rms;
           "landmark fix front cone and heading only"
           >:: test_landmark_fix_front_cone_and_heading_only;
           "goal approach gate already holds"
           >:: test_goal_approach_gate_already_holds;
           "goal approach front-left scan and recenter"
           >:: test_goal_approach_front_left_scan_and_recenter;
           "goal approach relooks after flee"
           >:: test_goal_approach_relooks_after_flee;
           "goal walk recovers after flee"
           >:: test_goal_walk_recovers_after_flee;
           "goal walk stop gate on final two legs"
           >:: test_goal_walk_stop_gate_on_final_two_legs;
         ])
