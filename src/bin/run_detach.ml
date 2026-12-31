(* gamepilot run ... --detach: the run started in the background
   (Live_run.Detach), not as a child of this terminal, under a run ID chosen
   here; this command waits for the run to take its console's claim and
   prints its ID, its watch page, how to stop it and its log, then exits.
   docs/design/Console-Control.md, the contract table's "Start a program
   run". *)

module Claim = Console_claim.Claim

let ( let* ) = Result.bind
let flag = "--detach"
let wait_s = 30.
let poll_s = 0.2
let log_tail_lines = 20

let label (args : Run_args.t) =
  match args.target with
  | Program id -> id
  | Plan_folder dir -> Filename.basename dir
  | Plan plan -> Filename.chop_extension (Filename.basename plan)
  | Sequence file -> Filename.chop_extension (Filename.basename file)
  | Resume_sequence id -> id

let log_file id =
  let runs = Repo_io.Repo_files.data_dir "GAMEPILOT_RUNS" "runs" in
  let dir = Filename.concat runs ".detached" in
  let* () =
    Repo_io.File_io.result (fun () ->
        if not (Sys.file_exists dir) then Sys.mkdir dir 0o755)
  in
  Ok (Filename.concat dir (id ^ ".out"))

let rec started ~root id deadline =
  match Claim.find_run ~root id with
  | Some v -> Some v
  | None when Unix.gettimeofday () > deadline -> None
  | None ->
      Unix.sleepf poll_s;
      started ~root id deadline

let tail path =
  match
    Repo_io.File_io.result (fun () ->
        In_channel.with_open_bin path In_channel.input_all)
  with
  | Error _ -> ""
  | Ok text ->
      let lines = String.split_on_char '\n' (String.trim text) in
      String.concat "\n"
        (List.filteri
           (fun i _ -> i >= List.length lines - log_tail_lines)
           lines)

let print_started id log (v : Claim.view) =
  Printf.printf "[Run] %s started on console %s (PID %d)\n" id v.key
    v.holder.pid;
  Option.iter
    (fun (d : Console_claim.Claim_record.daemon) ->
      Option.iter
        (Printf.printf "[Run] watch: http://127.0.0.1:%d/\n")
        d.watch_port)
    v.holder.daemon;
  Printf.printf "[Run] stop: gamepilot stop %s\n[Run] log: %s\n" id log

let start args parsed =
  let id = Live_run.Console_hold.run_id (label parsed) in
  let* log = log_file id in
  Unix.putenv Live_run.Detach.run_id_env id;
  let* () =
    Live_run.Detach.spawn ~exe:Sys.executable_name ~args:("run" :: args) ~log
  in
  let root = Claim.default_root () in
  match started ~root id (Unix.gettimeofday () +. wait_s) with
  | Some v ->
      print_started id log v;
      Ok 0
  | None ->
      Error
        (Printf.sprintf "run %s did not take a console within %.0f s; %s:\n%s"
           id wait_s log (tail log))

(* The run is asked of the scarce-run gate here and again in the child, which
   inherits this process's environment: a person's mark or an agent's launch
   id. *)
let main raw =
  let args = List.filter (( <> ) flag) raw in
  let* parsed = Run_args.parse args in
  Scarce_gate_verify.guard_run parsed (fun () ->
      Disk_floor_guard.guard ~flags:args (fun () -> start args parsed))
