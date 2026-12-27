(* Where the console's last save stands: the end pose of the last checkpoint
   that passed and saved on it, or the pose at a save a plan's own event made
   since (a run that saves and then fails leaves the console there), kept in
   the states folder. A series carries the end in memory from one checkpoint to
   the next (Checkpoint_series); this file carries it from one [gamepilot run]
   to the next (a queue runs each entry in its own process), so a start
   elsewhere is travelled to (Frlg_actions.Start_travel) rather than taken as
   holding. *)

open Pokemon_engine
module S = Pokemon_event_snapshot

let ( let* ) = Result.bind

let path ~states ~console_id =
  Filename.concat states
    (Option.value console_id ~default:"console" ^ ".last_end.json")

let of_json file = function
  | `Null -> Ok None
  | json -> (
      match S.observed_of_yojson json with
      | Ok at -> Ok (Some at)
      | Error e -> Error (file ^ ": " ^ e))

let load ~states ~console_id =
  let file = path ~states ~console_id in
  if not (Sys.file_exists file) then Ok None
  else Result.bind (Repo_io.Json_file.read file) (of_json file)

let write ~states ~console_id at =
  let* () = Census_cache.ensure_dir states in
  Repo_io.Json_file.write (path ~states ~console_id)
    (Option.fold ~none:`Null ~some:S.observed_to_yojson at)

let place = Option.fold ~none:"an unknown place" ~some:Pose.observed_to_string

let keep ~states ~console_id ~log ~saved at =
  match write ~states ~console_id at with
  | Ok () -> log ("[Run] " ^ saved ^ ": the last end is " ^ place at)
  | Error e -> log ("[Run] could not keep the last end: " ^ e)

(* Whatever --save-after-pass says: it governs only the save after a pass. With
   no serial port the console is not pressed (a dry run). *)
let on_saved ~states ~console_id ~log : Daemon_process.backend -> _ = function
  | Switch { serial = Some _; _ } ->
      Some (keep ~states ~console_id ~log ~saved:"saved mid-run")
  | Switch { serial = None; _ } | Mgba _ -> None

let after_pass ~states ~console_id ~log (backend : Daemon_process.backend) at =
  match backend with
  | Switch { serial = Some _; _ } ->
      keep ~states ~console_id ~log ~saved:"saved after the pass" at
  | Switch { serial = None; _ } | Mgba _ -> ()
