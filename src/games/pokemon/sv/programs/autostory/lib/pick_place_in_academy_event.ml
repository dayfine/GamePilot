module Pick_place_in_academy = Sv_actions.Pick_place_in_academy

let read_after read path =
  Result.map (fun bytes -> bytes :: read) (Repo_io.Repo_files.read_bytes path)

(* The files' bytes in the paths' order, or the first one's error. *)
let read_all paths =
  Result.map List.rev
    (List.fold_left
       (fun read path -> Result.bind read (fun read -> read_after read path))
       (Ok []) paths)

let run ~(backend : Wire.backend) ~place ~max_presses =
  match read_all (Pick_place_in_academy.templates place) with
  | Error e ->
      Error (Engine_run.Failure.cause ~repeats:true "pick_place_in_academy" e)
  | Ok template_pngs ->
      Pick_place_in_academy.run ~picture:backend.viewport ~template_pngs ~place
        ~max_presses
