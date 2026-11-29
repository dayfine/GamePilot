let ( let* ) = Result.bind

type loaded = {
  player_eye_png : string option;
  chamber_eye_png : string option;
  frame_dir : string option;
}

let read_file path =
  if not (Sys.file_exists path) then
    Error (Printf.sprintf "template file not found: %s" path)
  else Ok (In_channel.with_open_bin path In_channel.input_all)

let given env_var =
  match Sys.getenv_opt env_var with
  | Some p when p <> "" -> Result.map Option.some (read_file p)
  | _ -> Ok None

let load () =
  let* player_eye_png = given "GAMEPILOT_BDSP_PLAYER_EYE_PNG" in
  let* chamber_eye_png = given "GAMEPILOT_BDSP_CHAMBER_EYE_PNG" in
  let frame_dir =
    match Sys.getenv_opt "GAMEPILOT_BDSP_FRAME_DIR" with
    | Some "" | None -> None
    | Some dir -> Some dir
  in
  Ok { player_eye_png; chamber_eye_png; frame_dir }
