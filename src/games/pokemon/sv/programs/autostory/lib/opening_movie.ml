module Prompt = Sv_readers.Left_stick_prompt

let ( let* ) = Result.bind
let bedroom_box : Wire.box = { x = 0.435; y = 0.912; w = 0.046; h = 0.047 }
let opening_ms = 240_000
let stand_ms = 3000
let after_stand_ms = 5000
let walk_ms = 6000
let after_walk_ms = 1000
let prompt_exit_ms = 3000

let move x y hold_ms cooldown_ms =
  let* left_stick = Wire.stick x y in
  ignore
    (Effects.submit [ Wire.press ~left_stick ~hold_ms ~cooldown_ms [] ]
      : Wire.batch_done);
  Ok ()

let confirm_standing prompt =
  Effects.with_probes
    [ Prompt.probe prompt ]
    (fun () ->
      match
        Effects.await ~timeout_ms:prompt_exit_ms (Prompt.watcher prompt Gone)
      with
      | Holds _ -> Ok ()
      | Timeout -> Error "bedroom stick prompt did not clear after standing")

let run ~backend ~l_stick_png =
  let template = Effects.upload_template l_stick_png in
  let* prompt =
    Prompt.make ~backend ~template ~id:"sv.bedroom.l_stick" bedroom_box
  in
  let* () =
    Effects.with_probes
      [ Prompt.probe prompt ]
      (fun () ->
        Sv_actions.Advance_to_prompt.mash Wire.A ~duration_ms:opening_ms
          ~stop:(Prompt.watcher prompt Shown))
  in
  let* () = move 0. (-1.) stand_ms after_stand_ms in
  let* () = confirm_standing prompt in
  move (-1.) 0. walk_ms after_walk_ms
