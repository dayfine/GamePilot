module Input = Sv_actions.Story_input

type fail_reason =
  | No_olive_detected
  | Olive_stuck
  | Failed_walk_to_olive
  | Failed_push_total_distance
  | Camera_failed of Engine_run.Failure.cause

type push_outcome = Walked of int | Course_finished

type game_steps = {
  read_olive : unit -> Sv_readers.Olive_detector.box option;
  read_overworld : unit -> bool;
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  submit : Wire.command list -> unit;
  log : string -> unit;
}

type walk_factor = { cap_ms : int; factor : float }

type align_cfg = {
  max_attempts : int;
  half : float;
  tol_x : float;
  near_x : float;
  bias_x : float;
  min_y : float;
  init_scale : float;
  mid_scale : float;
  close_h : float;
  close_scale : float;
  min_hold_ms : int;
  ms_per_tick : int;
  nudge_ms : int;
}

let align_cfg =
  {
    max_attempts = 10;
    half = 0.5;
    tol_x = 0.025;
    near_x = 0.05;
    bias_x = 0.02;
    min_y = 0.1;
    init_scale = 130.;
    mid_scale = 100.;
    close_h = 0.35;
    close_scale = 50.;
    min_hold_ms = 120;
    ms_per_tick = 8;
    nudge_ms = 40;
  }

type move_cfg = {
  max_attempts : int;
  target_y : float;
  ref_y : float;
  scale : float;
  min_ms : int;
  wait_near_y : float;
  wait_far_ms : int;
  wait_near_ms : int;
  factors : walk_factor list;
  max_retries : int;
  settle_ms : int;
  back_ms : int;
  retry_push_ms : int;
  area_eps : float;
  pos_eps : float;
  detect_attempts : int;
  detect_retry_ms : int;
}

let move_cfg =
  {
    max_attempts = 20;
    target_y = 0.515;
    ref_y = 0.57;
    scale = 16_000.;
    min_ms = 160;
    wait_near_y = 0.40;
    wait_far_ms = 400;
    wait_near_ms = 800;
    factors =
      [
        { cap_ms = 160; factor = 0.40 };
        { cap_ms = 200; factor = 0.53 };
        { cap_ms = 240; factor = 0.69 };
        { cap_ms = 280; factor = 0.83 };
        { cap_ms = 320; factor = 0.91 };
      ];
    max_retries = 3;
    settle_ms = 7000;
    back_ms = 600;
    retry_push_ms = 1600;
    area_eps = 0.02;
    pos_eps = 0.05;
    detect_attempts = 2;
    detect_retry_ms = 2000;
  }

let ( let* ) = Result.bind
let full_circle_deg = 360.
let half_circle_deg = 180.

let deg_of_pa_rad rad =
  let deg = full_circle_deg -. (rad *. half_circle_deg /. Float.pi) in
  mod_float (mod_float deg full_circle_deg +. full_circle_deg) full_circle_deg

let fail_reason_to_string = function
  | No_olive_detected -> "olive not detected"
  | Olive_stuck -> "olive stuck after 3 pushes"
  | Failed_walk_to_olive -> "failed to walk up to the olive within 20 steps"
  | Failed_push_total_distance -> "failed to push olive target distance"
  | Camera_failed _ -> "camera turn failed"

let detect_olive steps ~stop_on_no_minimap =
  let rec attempt left =
    if stop_on_no_minimap && not (steps.read_overworld ()) then Ok None
    else
      match steps.read_olive () with
      | Some box -> Ok (Some box)
      | None when left <= 1 -> Error No_olive_detected
      | None ->
          Input.wait steps.submit move_cfg.detect_retry_ms;
          attempt (left - 1)
  in
  attempt move_cfg.detect_attempts

let face_heading steps ~stop_on_no_minimap ~heading_deg =
  match steps.face ~heading_deg with
  | Ok () -> Ok ()
  | Error _ when stop_on_no_minimap && not (steps.read_overworld ()) -> Ok ()
  | Error cause -> Error (Camera_failed cause)

let next_scale ~scale ~prev_dir ~dir ~olive_y ~olive_h =
  let s =
    if olive_y > align_cfg.half && scale > align_cfg.mid_scale then
      align_cfg.mid_scale
    else scale
  in
  let s =
    if olive_h > align_cfg.close_h && s > align_cfg.close_scale then
      align_cfg.close_scale
    else s
  in
  if prev_dir <> 0 && dir = -prev_dir then s *. align_cfg.half else s

let strafe_for_box steps ~scale ~prev_dir (box : Sv_readers.Olive_detector.box)
    =
  let cx, cy = Sv_readers.Olive_detector.center box in
  let diff = cx -. align_cfg.half in
  steps.log
    (Printf.sprintf "SV olive: align cx=%.3f cy=%.3f h=%.3f" cx cy box.h);
  if Float.abs diff < align_cfg.tol_x then `Done (Some box)
  else
    let dir = if diff > 0. then 1 else -1 in
    let scale = next_scale ~scale ~prev_dir ~dir ~olive_y:cy ~olive_h:box.h in
    let safe_y = Float.max cy align_cfg.min_y in
    let hold_ms =
      max
        (int_of_float ((Float.abs diff +. align_cfg.bias_x) *. scale /. safe_y)
        * align_cfg.ms_per_tick)
        align_cfg.min_hold_ms
    in
    let release_ms =
      if Float.abs diff < align_cfg.near_x then move_cfg.wait_near_ms
      else move_cfg.wait_far_ms
    in
    Input.stick_with steps.submit (float_of_int dir, 0.) ~hold_ms ~release_ms;
    `Next (box, scale, dir)

let align_step steps ~stop_on_no_minimap ~heading_deg ~scale ~prev_dir =
  let* () = face_heading steps ~stop_on_no_minimap ~heading_deg in
  if stop_on_no_minimap && not (steps.read_overworld ()) then Ok (`Done None)
  else (
    Input.stick_with steps.submit (0., 1.) ~hold_ms:align_cfg.nudge_ms
      ~release_ms:move_cfg.min_ms;
    let* opt = detect_olive steps ~stop_on_no_minimap in
    match opt with
    | None -> Ok (`Done None)
    | Some box -> Ok (strafe_for_box steps ~scale ~prev_dir box))

let align_to_olive steps ?(stop_on_no_minimap = false) ~heading_deg () =
  let rec loop i last scale prev_dir =
    if i >= align_cfg.max_attempts then Ok last
    else
      let* res =
        align_step steps ~stop_on_no_minimap ~heading_deg ~scale ~prev_dir
      in
      match res with
      | `Done opt -> Ok opt
      | `Next (box, scale', dir') -> loop (i + 1) (Some box) scale' dir'
  in
  loop 0 None align_cfg.init_scale 0

let walking_factor ms =
  match List.find_opt (fun wf -> ms <= wf.cap_ms) move_cfg.factors with
  | Some wf -> wf.factor
  | None -> 1.0

let step_toward_olive steps cy =
  let dy = move_cfg.ref_y -. cy in
  let hold_ms =
    max (int_of_float (dy *. dy *. move_cfg.scale)) move_cfg.min_ms
  in
  let release_ms =
    if cy > move_cfg.wait_near_y then move_cfg.wait_near_ms
    else move_cfg.wait_far_ms
  in
  Input.stick_with steps.submit (0., 1.) ~hold_ms ~release_ms;
  int_of_float (float_of_int hold_ms *. walking_factor hold_ms)

let is_close (box : Sv_readers.Olive_detector.box) cy =
  cy > move_cfg.target_y || box.w > align_cfg.close_h
  || box.h > align_cfg.close_h

let walk_up_to_olive steps ?(stop_on_no_minimap = false) () =
  let rec loop i walked =
    if i >= move_cfg.max_attempts then Error Failed_walk_to_olive
    else
      let* opt = detect_olive steps ~stop_on_no_minimap in
      match opt with
      | None -> Ok Course_finished
      | Some box ->
          let _, cy = Sv_readers.Olive_detector.center box in
          if is_close box cy then Ok (Walked walked)
          else loop (i + 1) (walked + step_toward_olive steps cy)
  in
  loop 0 0

let olive_stuck (b1 : Sv_readers.Olive_detector.box)
    (b2 : Sv_readers.Olive_detector.box) =
  Float.abs ((b1.w *. b1.h) -. (b2.w *. b2.h)) < move_cfg.area_eps
  && Float.abs (b1.x -. b2.x) < move_cfg.pos_eps
  && Float.abs (b1.y -. b2.y) < move_cfg.pos_eps

let push_once steps ~stop_on_no_minimap ~before ~push_ms =
  let rec try_push j cur_push =
    steps.log (Printf.sprintf "SV olive: pushing forward %d ms" cur_push);
    Input.stick_with steps.submit (0., 1.) ~hold_ms:cur_push
      ~release_ms:move_cfg.settle_ms;
    let* after = detect_olive steps ~stop_on_no_minimap in
    match after with
    | None -> Ok Course_finished
    | Some b2 when not (olive_stuck before b2) -> Ok (Walked cur_push)
    | Some _ ->
        steps.log "SV olive: stuck; backing up and retrying push.";
        Input.stick_with steps.submit (0., -1.) ~hold_ms:move_cfg.back_ms
          ~release_ms:move_cfg.wait_near_ms;
        if j + 1 >= move_cfg.max_retries then Error Olive_stuck
        else try_push (j + 1) move_cfg.retry_push_ms
  in
  try_push 0 push_ms

let ( let*? ) res f =
  match res with
  | Error _ as e -> e
  | Ok None -> Ok (`Stop Course_finished)
  | Ok (Some v) -> f v

let push_cycle steps ~stop_on_no_minimap ~heading_deg ~total_ms ~push_ms ~walked
    =
  let*? _ = align_to_olive steps ~stop_on_no_minimap ~heading_deg () in
  let* walked_up = walk_up_to_olive steps ~stop_on_no_minimap () in
  match walked_up with
  | Course_finished -> Ok (`Stop Course_finished)
  | Walked w when walked + w >= total_ms -> Ok (`Stop (Walked (walked + w)))
  | Walked w -> (
      let*? _ = align_to_olive steps ~stop_on_no_minimap ~heading_deg () in
      let*? b1 = detect_olive steps ~stop_on_no_minimap in
      let* pushed = push_once steps ~stop_on_no_minimap ~before:b1 ~push_ms in
      match pushed with
      | Course_finished -> Ok (`Stop Course_finished)
      | Walked p ->
          let total = walked + w + p in
          steps.log (Printf.sprintf "SV olive: walked %d/%d ms" total total_ms);
          if total > total_ms then Ok (`Stop (Walked total))
          else Ok (`More total))

let push_olive_forward steps ?(stop_on_no_minimap = false) ~heading_deg
    ~total_ms ~push_ms () =
  let rec loop i walked =
    if i >= align_cfg.max_attempts then Error Failed_push_total_distance
    else
      let* step =
        push_cycle steps ~stop_on_no_minimap ~heading_deg ~total_ms ~push_ms
          ~walked
      in
      match step with
      | `Stop outcome -> Ok outcome
      | `More walked' -> loop (i + 1) walked'
  in
  loop 0 0
