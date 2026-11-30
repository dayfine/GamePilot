let load () =
  match Sys.getenv_opt "GAMEPILOT_BDSP_FRAME_DIR" with
  | Some "" | None -> None
  | Some dir -> Some dir
