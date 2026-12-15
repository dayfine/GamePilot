module Pick_place_in_academy = Sv_actions.Pick_place_in_academy

let read_all paths =
  List.fold_right
    (fun path acc ->
      Result.bind acc (fun read ->
          Result.map
            (fun bytes -> bytes :: read)
            (Repo_io.Repo_files.read_bytes path)))
    paths (Ok [])

let run ~(backend : Wire.backend) ~place ~max_presses =
  match read_all (Pick_place_in_academy.templates place) with
  | Error e ->
      Error (Engine_run.Failure.cause ~repeats:true "pick_place_in_academy" e)
  | Ok template_pngs ->
      Pick_place_in_academy.run ~picture:backend.viewport ~template_pngs ~place
        ~max_presses
