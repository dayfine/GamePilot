let variable = "GAMEPILOT_SV_PLACE_MAPS"

let read () =
  match Sys.getenv_opt variable with
  | None | Some "" -> Ok None
  | Some folder ->
      Sv_walk_live.Point_map_files.read folder
      |> Result.map Option.some
      |> Result.map_error (fun e -> variable ^ ": " ^ e)
