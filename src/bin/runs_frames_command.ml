(* gamepilot runs frames RUN_DIR [--step S] [--from S] [--to S] [--out FILE]

   A contact sheet of a run's recorded frames (frames/index.jsonl): a grid of
   frames, 320x180 each, labelled with their time and event, in one image.
   Run_record.Frame_sheet picks the frames; the daemon's contact_sheet tool,
   built beside gamepilot_daemon, draws them. *)

module F = Run_record.Frame_sheet

let ( let* ) = Result.bind

let usage =
  "  gamepilot runs frames RUN_DIR [--step S] [--from S] [--to S] [--out FILE]\n"

let max_frames = 48

type flags = { run_dir : string option; window : F.window; out : string option }

let seconds flag v =
  match float_of_string_opt v with
  | Some s when s >= 0. -> Ok (Some s)
  | _ -> Error (Printf.sprintf "bad %s %s" flag v)

(* The window with one time flag set. *)
let with_time (w : F.window) flag v =
  let* s = seconds flag v in
  match flag with
  | "--step" -> Ok { w with every_s = s }
  | "--from" -> Ok { w with from_s = s }
  | _ -> Ok { w with to_s = s }

let rec parse f = function
  | [] -> Ok f
  | (("--step" | "--from" | "--to") as flag) :: v :: rest ->
      let* window = with_time f.window flag v in
      parse { f with window } rest
  | "--out" :: v :: rest -> parse { f with out = Some v } rest
  | a :: rest when f.run_dir = None && not (String.starts_with ~prefix:"-" a) ->
      parse { f with run_dir = Some a } rest
  | a :: _ -> Error ("unknown argument " ^ a)

(* The contact_sheet tool beside the daemon; a relative path (the repo's
   daemon/build) is looked up from here and each parent. *)
let tool () =
  let name = if Sys.win32 then "contact_sheet.exe" else "contact_sheet" in
  let daemon_dir = Filename.dirname (Repo_io.Repo_files.default_daemon ()) in
  let path = Filename.concat daemon_dir name in
  if Sys.file_exists path || not (Filename.is_relative path) then Ok path
  else
    Option.to_result
      ~none:(path ^ " not found: build the daemon or set GAMEPILOT_DAEMON")
      (Repo_io.Repo_files.locate path)

let run_tool argv =
  let spawn () =
    Unix.create_process argv.(0) argv Unix.stdin Unix.stdout Unix.stderr
  in
  let* status =
    Repo_io.File_io.result (fun () -> snd (Unix.waitpid [] (spawn ())))
  in
  if status = Unix.WEXITED 0 then Ok () else Error (argv.(0) ^ " failed")

let read_index frames_dir =
  let index = Filename.concat frames_dir "index.jsonl" in
  let* text =
    Repo_io.File_io.result (fun () ->
        In_channel.with_open_bin index In_channel.input_all)
  in
  F.of_index text

let tile frames_dir (f : F.frame) =
  [ Filename.concat frames_dir f.file; F.label f ]

let sheet ~run_dir ~window ~out =
  let frames_dir = Filename.concat run_dir "frames" in
  let* frames = read_index frames_dir in
  let* tool = tool () in
  match F.pick window frames with
  | [] -> Error ("no recorded frames in the window in " ^ frames_dir)
  | picked ->
      let tiles = List.concat_map (tile frames_dir) picked in
      let* () = run_tool (Array.of_list ([ tool; "--out"; out ] @ tiles)) in
      Printf.printf "%s (%d frames)\n" out (List.length picked);
      Ok 0

let default_out run_dir =
  Filename.concat
    (Filename.get_temp_dir_name ())
    (Filename.basename run_dir ^ "-frames.jpg")

let main args =
  let window =
    { F.every_s = None; from_s = None; to_s = None; max = max_frames }
  in
  let* f = parse { run_dir = None; window; out = None } args in
  let* run_dir =
    Option.to_result ~none:"runs frames needs a run folder" f.run_dir
  in
  let out = Option.value f.out ~default:(default_out run_dir) in
  sheet ~run_dir ~window:f.window ~out
