module Pick_place = Sv_actions.Pick_place

let run ~(backend : Wire.backend) ~place ~max_presses =
  match Repo_io.Repo_files.read_bytes (Pick_place.template place) with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "pick_place" e)
  | Ok template_png ->
      Pick_place.run ~picture:backend.viewport ~template_png ~place ~max_presses
