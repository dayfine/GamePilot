let press_hold_ms = 120
let press_cooldown_ms = 300
let submit cs = ignore (Effects.submit cs : Wire.batch_done)
let sleep_ms ms = submit [ Wire.press ~hold_ms:0 ~cooldown_ms:ms [] ]

let press_a () =
  submit
    [
      Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:press_cooldown_ms
        [ Wire.A ];
    ]

let overworld_shown () =
  Option.fold ~none:false ~some:Sv_readers.Overworld.shown
    (Switch.Fresh_frame.read ())

let now_ms () = int_of_float (Effects.now ())

let live_game_steps : Enter_save.game_steps =
  { sleep_ms; press_a; overworld_shown; now_ms }

let run ~log ~picture =
  Effects.with_probes (Sv_readers.Overworld.probes ~picture) (fun () ->
      Enter_save.run ~log live_game_steps)
