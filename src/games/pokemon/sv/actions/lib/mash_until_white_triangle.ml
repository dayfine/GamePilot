module Triangle = Sv_readers.White_triangle

let failure ~button ~limit_ms =
  Engine_run.Failure.cause "white_triangle"
    (Printf.sprintf
       "no white triangle at the top right after mashing %s for %d ms"
       (Wire.string_of_button button)
       limit_ms)

let mash ~button ~limit_ms () =
  Advance_to_prompt.mash button ~duration_ms:limit_ms
    ~stop:(Triangle.watcher ())
  |> Result.map_error (fun _ -> failure ~button ~limit_ms)

let run ~picture ~template_png ~button ~limit_ms =
  let template = Effects.upload_template template_png in
  Effects.with_probes
    (Triangle.probes ~picture ~template)
    (mash ~button ~limit_ms)
