let poll_timeout_ms = 500
let queue_lead_ms = 500.0
let press_hold_ms = 100
let press_cooldown_ms = 150

let press_a () =
  [
    Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:press_cooldown_ms [ Wire.A ];
  ]

let rec wait_until_ms ~lease_renew_ms ~last_lease_ms ~target_ms ~gate_frame =
  let now_ms = Effects.now () in
  let last_lease_ms =
    if now_ms -. last_lease_ms >= lease_renew_ms then (
      Effects.renew_lease ();
      now_ms)
    else last_lease_ms
  in
  if now_ms >= target_ms then gate_frame
  else
    match
      Effects.await ~timeout_ms:poll_timeout_ms
        (fun (m : Effects.measurements) -> m.t_ms >= target_ms)
    with
    | Effects.Holds frame ->
        wait_until_ms ~lease_renew_ms ~last_lease_ms ~target_ms
          ~gate_frame:(Some frame)
    | Effects.Timeout ->
        wait_until_ms ~lease_renew_ms ~last_lease_ms ~target_ms ~gate_frame

let log_press_timing ~log ~open_t_ms ~confirm_t_ms ~session_ms ~gate_frame
    ~opening (confirm : Wire.batch_done) =
  let gate =
    match gate_frame with
    | None -> "no new frame"
    | Some (frame : Effects.measurements) ->
        Printf.sprintf "seq=%d t=%.3fms" frame.seq frame.t_ms
  in
  let opening =
    match opening with
    | None -> "none"
    | Some (batch : Wire.batch_done) ->
        Printf.sprintf "%s done=%.3fms" batch.batch_id batch.t_ms
  in
  let duration_ms = float_of_int (press_hold_ms + press_cooldown_ms) in
  let completion_slip_ms = confirm.t_ms -. confirm_t_ms -. duration_ms in
  log
    (Printf.sprintf
       "Trigger timing (daemon clock): open scheduled=%.3fms queued from \
        session=%.3fms (%+.3fms), gate=[%s], open batch=[%s]; confirm \
        scheduled=%.3fms batch=%s done=%.3fms duration=%.0fms completion \
        slip=%+.3fms"
       open_t_ms session_ms (session_ms -. open_t_ms) gate opening confirm_t_ms
       confirm.batch_id confirm.t_ms duration_ms completion_slip_ms)

let fire ~log ~lease_renew_ms ~open_press ~open_t_ms ~confirm_t_ms =
  let gate_frame =
    wait_until_ms ~lease_renew_ms ~last_lease_ms:(Effects.now ())
      ~target_ms:(open_t_ms -. queue_lead_ms)
      ~gate_frame:None
  in
  let session_ms = Effects.now () in
  let opening =
    if open_press then
      Some (Effects.submit_at ~start_at_t_ms:open_t_ms (press_a ()))
    else None
  in
  let batch_done = Effects.submit_at ~start_at_t_ms:confirm_t_ms (press_a ()) in
  log_press_timing ~log ~open_t_ms ~confirm_t_ms ~session_ms ~gate_frame
    ~opening batch_done;
  batch_done
