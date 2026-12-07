module Triangle = Sv_readers.White_triangle

let failure ~button ~limit_ms =
  Engine_run.Failure.cause "white_triangle"
    (Printf.sprintf
       "no white triangle at the top right after mashing %s for %d ms"
       (Wire.string_of_button button)
       limit_ms)

(* The fork's run_until: the mash, cancelled once the watcher holds. *)
let mash ~button ~limit_ms () =
  let presses = Switch.Switch_presses.mash_presses button limit_ms in
  match Effects.race presses ~stop:(Triangle.watcher ()) with
  | Stopped _ -> Ok ()
  | Finished _ -> Error (failure ~button ~limit_ms)

let run ~picture ~template_png ~button ~limit_ms =
  let template = Effects.upload_template template_png in
  Effects.with_probes
    (Triangle.probes ~picture ~template)
    (mash ~button ~limit_ms)
