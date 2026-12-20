(* Where the console's last save stands: the end pose of the last checkpoint
   that passed and saved on it, kept in the states folder. A series carries
   the end in memory from one checkpoint to the next (Checkpoint_series); this
   file carries it from one [gamepilot run] to the next (a queue runs each
   entry in its own process), so a start elsewhere is travelled to
   (Frlg_actions.Start_travel) rather than taken as holding. *)

module S = Pokemon_event_snapshot

let ( let* ) = Result.bind

let path ~states ~console_id =
  Filename.concat states
    (Option.value console_id ~default:"console" ^ ".last_end.json")

let load ~states ~console_id =
  let file = path ~states ~console_id in
  if not (Sys.file_exists file) then Ok None
  else
    let* json = Repo_io.Json_file.read file in
    Result.map Option.some
      (Result.map_error (fun e -> file ^ ": " ^ e) (S.observed_of_yojson json))

let write ~states ~console_id at =
  let* () = Census_cache.ensure_dir states in
  Repo_io.Json_file.write (path ~states ~console_id) (S.observed_to_yojson at)
