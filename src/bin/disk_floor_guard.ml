(* Pre-run free-space gate for CLI run commands: skips [--dry-run], logs
   warnings to stderr below the warning floor, and refuses with exit 1 below
   the refuse floor (Run_record.Disk_floor). *)

let guard ?(flags = []) body =
  if List.mem "--dry-run" flags then body ()
  else
    match
      Run_record.Disk_floor.check
        ~runs_dir:(Run_record.default_runs_dir ())
        ~log:prerr_endline ()
    with
    | Ok () -> body ()
    | Error msg ->
        prerr_endline ("gamepilot: " ^ msg);
        Ok 1
