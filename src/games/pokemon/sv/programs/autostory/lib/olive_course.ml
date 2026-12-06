module Input = Sv_actions.Story_input
module Roll = Olive_roll

let ( let* ) = Result.bind
let deg = Roll.deg_of_pa_rad

type leg = { rad : float; total_ms : int; push_ms : int }
type corner_step = { face_rad : float; walk_ms : int }

type course = {
  release_ms : int;
  settle_short_ms : int;
  settle_long_ms : int;
  entry_walk_ms : int;
  retries : int;
  final_retries : int;
  back_short_ms : int;
  back_mid_ms : int;
  back_long_ms : int;
  back_far_ms : int;
  ram_short_ms : int;
  ram_long_ms : int;
  sec1 : leg;
  sec1_retry : leg;
  c1b_short : corner_step list;
  c1b_long : corner_step list;
  north_rad : float;
  sec2_1 : leg;
  sec2_2 : leg;
  sec2_2_fence : leg;
  sec2_2_nudge_back_ms : int;
  sec2_3 : leg;
  c2b : corner_step list;
  hump_rad : float;
  sec3_1_total_ms : int;
  sec3_1_retry_ms : int;
  sec3_total_ms : int;
  sec3_push_ms : int;
  c3b : corner_step list;
  sec4_1 : leg;
  sec4_ram_recovery : leg;
  final_legs : leg list;
}

let cfg =
  {
    release_ms = 400;
    settle_short_ms = 5000;
    settle_long_ms = 7000;
    entry_walk_ms = 3200;
    retries = 2;
    final_retries = 3;
    back_short_ms = 400;
    back_mid_ms = 800;
    back_long_ms = 1600;
    back_far_ms = 4000;
    ram_short_ms = 800;
    ram_long_ms = 1200;
    sec1 = { rad = 4.38; total_ms = 7200; push_ms = 600 };
    sec1_retry = { rad = 4.38; total_ms = 800; push_ms = 400 };
    c1b_short =
      [
        { face_rad = 2.74; walk_ms = 1600 };
        { face_rad = 4.328; walk_ms = 1600 };
        { face_rad = 1.22; walk_ms = 600 };
      ];
    c1b_long =
      [
        { face_rad = 2.74; walk_ms = 3200 };
        { face_rad = 4.328; walk_ms = 3200 };
        { face_rad = 1.22; walk_ms = 800 };
      ];
    north_rad = 5.95;
    sec2_1 = { rad = 5.95; total_ms = 400; push_ms = 400 };
    sec2_2 = { rad = 5.8; total_ms = 2000; push_ms = 400 };
    sec2_2_fence = { rad = 4.28; total_ms = 800; push_ms = 600 };
    sec2_2_nudge_back_ms = 160;
    sec2_3 = { rad = 5.95; total_ms = 7600; push_ms = 600 };
    c2b =
      [
        { face_rad = 4.5; walk_ms = 1600 };
        { face_rad = 5.86; walk_ms = 2400 };
        { face_rad = 2.76; walk_ms = 400 };
      ];
    hump_rad = 1.27;
    sec3_1_total_ms = 2800;
    sec3_1_retry_ms = 1600;
    sec3_total_ms = 4400;
    sec3_push_ms = 1000;
    c3b =
      [ { face_rad = 3.0; walk_ms = 1200 }; { face_rad = 1.17; walk_ms = 800 } ];
    sec4_1 = { rad = 6.0; total_ms = 400; push_ms = 400 };
    sec4_ram_recovery = { rad = 5.8; total_ms = 800; push_ms = 600 };
    final_legs =
      [
        { rad = 6.0; total_ms = 2000; push_ms = 600 };
        { rad = 5.8; total_ms = 800; push_ms = 600 };
        { rad = 6.0; total_ms = 1600; push_ms = 600 };
        { rad = 6.1; total_ms = 1600; push_ms = 600 };
      ];
  }

let failed msg =
  Engine_run.Failure.cause "olive_roll_failed"
    ("SV olive_roll: " ^ msg
   ^ " Reload the save made at the checkpoint's start and run it again.")

let map_fail = function
  | Ok v -> Ok v
  | Error (Roll.Camera_failed cause) -> Error cause
  | Error reason -> Error (failed (Roll.fail_reason_to_string reason))

let move steps (x, y) hold_ms =
  Input.stick_with steps.Roll.submit (x, y) ~hold_ms ~release_ms:cfg.release_ms

let rec play_corner steps = function
  | [] -> Ok ()
  | s :: rest ->
      let* () = steps.Roll.face ~heading_deg:(deg s.face_rad) in
      move steps (0., 1.) s.walk_ms;
      play_corner steps rest

let back_and_wait steps back_ms wait_ms =
  move steps (0., -1.) back_ms;
  Input.wait steps.Roll.submit wait_ms

let back_nudge_wait steps =
  move steps (0., -1.) cfg.sec2_2.total_ms;
  move steps (0., 1.) cfg.back_short_ms;
  Input.wait steps.Roll.submit cfg.settle_short_ms

let back_and_ram steps ram_ms =
  move steps (0., -1.) cfg.back_short_ms;
  move steps (0., 1.) ram_ms;
  Input.wait steps.Roll.submit cfg.settle_long_ms

let push_leg steps ?(stop_on_no_minimap = false) leg =
  Roll.push_olive_forward steps ~stop_on_no_minimap ~heading_deg:(deg leg.rad)
    ~total_ms:leg.total_ms ~push_ms:leg.push_ms ()

let rec push_then_walk steps ~retry_leg left leg =
  let run_once () =
    let* _ = push_leg steps leg in
    let* _ = Roll.walk_up_to_olive steps () in
    Ok ()
  in
  match run_once () with
  | Ok () | Error Roll.Olive_stuck -> Ok ()
  | Error (Roll.No_olive_detected | Roll.Failed_walk_to_olive) when left > 1 ->
      back_and_wait steps cfg.back_long_ms cfg.settle_short_ms;
      push_then_walk steps ~retry_leg (left - 1) retry_leg
  | Error e -> map_fail (Error e)

let rec section_2_1 steps left =
  match push_leg steps cfg.sec2_1 with
  | Ok _ -> Ok ()
  | Error Roll.No_olive_detected when left > 1 ->
      back_nudge_wait steps;
      section_2_1 steps (left - 1)
  | Error (Roll.Failed_walk_to_olive | Roll.Olive_stuck) when left > 1 ->
      back_and_ram steps cfg.ram_long_ms;
      Ok ()
  | Error e -> map_fail (Error e)

let recenter_north steps =
  move steps (0., -1.) cfg.back_mid_ms;
  let* _ =
    map_fail (Roll.align_to_olive steps ~heading_deg:(deg cfg.north_rad) ())
  in
  move steps (0., -1.) cfg.back_far_ms;
  Ok ()

let recover_fence_2_2 steps =
  move steps (0., -1.) cfg.sec2_2_nudge_back_ms;
  move steps (-1., 0.) cfg.back_mid_ms;
  move steps (0., 1.) cfg.back_long_ms;
  let heading_deg = deg cfg.sec2_2_fence.rad in
  let* _ = map_fail (Roll.align_to_olive steps ~heading_deg ()) in
  let* _ = map_fail (Roll.walk_up_to_olive steps ()) in
  let* _ = map_fail (push_leg steps cfg.sec2_2_fence) in
  let* _ = map_fail (Roll.align_to_olive steps ~heading_deg ()) in
  let* _ = map_fail (Roll.walk_up_to_olive steps ()) in
  move steps (0., -1.) cfg.back_short_ms;
  play_corner steps cfg.c1b_long

let rec section_2_2 steps left =
  match push_leg steps cfg.sec2_2 with
  | Ok _ | Error Roll.Failed_push_total_distance -> Ok ()
  | Error Roll.Olive_stuck when left > 1 ->
      let* () = recover_fence_2_2 steps in
      section_2_2 steps (left - 1)
  | Error Roll.No_olive_detected when left > 1 ->
      back_and_wait steps cfg.back_long_ms cfg.settle_short_ms;
      section_2_2 steps (left - 1)
  | Error Roll.Failed_walk_to_olive when left > 1 ->
      back_and_ram steps cfg.ram_long_ms;
      section_2_2 steps (left - 1)
  | Error e -> map_fail (Error e)

let rec section_3_1 steps left total_ms =
  let leg = { rad = cfg.hump_rad; total_ms; push_ms = cfg.sec3_push_ms } in
  match push_leg steps leg with
  | Ok (Roll.Walked w) -> Ok w
  | Ok Roll.Course_finished -> Ok total_ms
  | Error Roll.No_olive_detected when left > 1 ->
      back_nudge_wait steps;
      section_3_1 steps (left - 1) cfg.sec3_1_retry_ms
  | Error (Roll.Failed_walk_to_olive | Roll.Olive_stuck) when left > 1 ->
      back_and_ram steps cfg.ram_long_ms;
      section_3_1 steps (left - 1) cfg.sec3_1_retry_ms
  | Error e -> map_fail (Error e)

let rec section_3_2 steps left total_ms =
  let heading_deg = deg cfg.hump_rad in
  let leg = { rad = cfg.hump_rad; total_ms; push_ms = cfg.sec3_push_ms } in
  let run_once () =
    let* _ = push_leg steps leg in
    move steps (0., -1.) cfg.back_mid_ms;
    let* _ = Roll.align_to_olive steps ~heading_deg () in
    let* _ = Roll.walk_up_to_olive steps () in
    Ok ()
  in
  match run_once () with
  | Ok () -> Ok ()
  | Error Roll.No_olive_detected when left > 1 ->
      back_and_wait steps cfg.back_long_ms cfg.settle_long_ms;
      section_3_2 steps (left - 1) (total_ms + cfg.back_long_ms)
  | Error (Roll.Failed_walk_to_olive | Roll.Olive_stuck) when left > 1 ->
      back_and_ram steps cfg.ram_long_ms;
      section_3_2 steps (left - 1) total_ms
  | Error e -> map_fail (Error e)

let rec section_4_1 steps left =
  let heading_deg = deg cfg.sec4_1.rad in
  let run_once () =
    let* _ = Roll.align_to_olive steps ~heading_deg () in
    let* _ = Roll.walk_up_to_olive steps () in
    let* _ = push_leg steps cfg.sec4_1 in
    Ok ()
  in
  match run_once () with
  | Ok () -> Ok ()
  | Error Roll.No_olive_detected when left > 1 ->
      back_and_wait steps cfg.back_long_ms cfg.settle_long_ms;
      section_4_1 steps (left - 1)
  | Error (Roll.Failed_walk_to_olive | Roll.Olive_stuck) when left > 1 ->
      back_and_ram steps cfg.ram_short_ms;
      section_4_1 steps (left - 1)
  | Error e -> map_fail (Error e)

let rec run_final_legs steps = function
  | [] -> Ok (Roll.Walked 0)
  | leg :: rest ->
      let* outcome = push_leg steps ~stop_on_no_minimap:true leg in
      if outcome = Roll.Course_finished then Ok Roll.Course_finished
      else run_final_legs steps rest

let rec section_4_2 steps left =
  match run_final_legs steps cfg.final_legs with
  | Ok Roll.Course_finished -> Ok ()
  | Ok (Roll.Walked _) ->
      if not (steps.Roll.read_overworld ()) then Ok ()
      else Error (failed "failed to finish Olive Roll in the last stretch.")
  | Error Roll.No_olive_detected when left > 1 ->
      back_and_wait steps cfg.back_long_ms cfg.settle_long_ms;
      section_4_2 steps (left - 1)
  | Error (Roll.Failed_walk_to_olive | Roll.Olive_stuck) when left > 1 ->
      back_and_ram steps cfg.ram_long_ms;
      let _ = push_leg steps ~stop_on_no_minimap:true cfg.sec4_ram_recovery in
      if not (steps.Roll.read_overworld ()) then Ok ()
      else section_4_2 steps (left - 1)
  | Error e -> map_fail (Error e)

let run steps =
  steps.Roll.log "SV olive_roll: starting course.";
  move steps (0., 1.) cfg.entry_walk_ms;
  let* () =
    push_then_walk steps ~retry_leg:cfg.sec1_retry cfg.retries cfg.sec1
  in
  let* () = play_corner steps cfg.c1b_short in
  let* () = section_2_1 steps cfg.retries in
  let* () = recenter_north steps in
  let* () = section_2_2 steps cfg.retries in
  let* () = recenter_north steps in
  let* () = push_then_walk steps ~retry_leg:cfg.sec2_3 cfg.retries cfg.sec2_3 in
  let* () = play_corner steps cfg.c2b in
  let* walked_3_1 = section_3_1 steps cfg.retries cfg.sec3_1_total_ms in
  let rem_3_2 = max 0 (cfg.sec3_total_ms - walked_3_1) in
  let* () = section_3_2 steps cfg.retries rem_3_2 in
  let* () = play_corner steps cfg.c3b in
  let* () = section_4_1 steps cfg.retries in
  let* () = section_4_2 steps cfg.final_retries in
  steps.Roll.log "SV olive_roll: finish line reached (minimap gone).";
  Ok ()
