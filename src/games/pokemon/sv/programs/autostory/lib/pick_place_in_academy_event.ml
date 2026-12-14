module Pick_place_in_academy = Sv_actions.Pick_place_in_academy

let run ~(backend : Wire.backend) ~place ~max_presses =
  match
    Repo_io.Repo_files.read_bytes (Pick_place_in_academy.template place)
  with
  | Error e ->
      Error (Engine_run.Failure.cause ~repeats:true "pick_place_in_academy" e)
  | Ok template_png ->
      Pick_place_in_academy.run ~picture:backend.viewport ~template_png ~place
        ~max_presses
