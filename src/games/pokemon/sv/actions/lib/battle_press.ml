let press_hold_ms = 80
let nav_cooldown_ms = 200
let settle_ms = 450
let poll_ms = 120
let submit cs = ignore (Effects.submit cs : Wire.batch_done)

let press ?(cooldown_ms = nav_cooldown_ms) b =
  submit [ Wire.press ~hold_ms:press_hold_ms ~cooldown_ms [ b ] ]

let wait_ms ms = submit [ Wire.press ~hold_ms:0 ~cooldown_ms:ms [] ]
let now_ms () = int_of_float (Effects.now ())
let read_frame () = Switch.Fresh_frame.read ()

let wait_until ~timeout_ms pred =
  let deadline = now_ms () + timeout_ms in
  let rec loop () =
    match pred () with
    | Some v -> Some v
    | None when now_ms () >= deadline -> None
    | None ->
        wait_ms poll_ms;
        loop ()
  in
  loop ()

let step_cursor ~read ~max_steps target =
  let rec loop steps =
    match wait_until ~timeout_ms:settle_ms read with
    | Some cur when cur = target -> true
    | Some cur when steps < max_steps ->
        press (if target > cur then Wire.Down else Wire.Up);
        loop (steps + 1)
    | _ -> false
  in
  loop 0
