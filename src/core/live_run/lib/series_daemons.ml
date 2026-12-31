(* The daemons of a checkpoint series, one per run, each asking for the ports
   the one before it bound, and the series they serve, told to the watch page
   (Series_watch). The daemons' start and ports are moved unchanged from FRLG's
   Checkpoint_live_run. *)

type series = {
  info : Run_record.info;
  mode : string;
  checkpoints : string list;
}

type t = {
  series : series;
  watched : Series_watch.t; (* The series on the watch page as one run. *)
  daemon : string;
  target : Daemon_process.target;
  flags : string list;
  port : int;
  watch : Daemon_process.watch option;
  bound : (int * int option) option ref;
      (* The ports the last daemon bound (program, page). *)
}

let create ~daemon ~target ~flags ~port ~watch series =
  let watched =
    Series_watch.start watch series.info ~mode:series.mode series.checkpoints
  in
  { series; watched; daemon; target; flags; port; watch; bound = ref None }

let create_for_runs ~daemon ~runs_dir ~target ~viewport ?(program_flags = [])
    ~daemon_flags ~port ~watch series =
  let flags =
    Daemon_process.viewport_args (Daemon_process.target_backend target) viewport
    @ program_flags @ daemon_flags
  in
  let watch = Watch_hub.for_runs_dir ~daemon ~runs_dir watch in
  create ~daemon ~target ~flags ~port ~watch series

let run_name ?(unit_name = "run") ?attempts ~id ~n ~attempt () =
  let base = Printf.sprintf "%s %s %d" id unit_name n in
  match attempts with
  | Some total when total > 1 ->
      Printf.sprintf "%s attempt %d/%d" base attempt total
  | Some _ -> base
  | None ->
      if attempt > 1 then Printf.sprintf "%s attempt %d" base attempt else base

let format_ending ~name ?(suffix = "") = function
  | Ok () ->
      ( "PASS " ^ name ^ suffix,
        { Run_record.result = "pass"; at = ""; reason = "" } )
  | Error (at, reason) ->
      ( Printf.sprintf "FAIL %s at %s: %s%s" name at reason suffix,
        { Run_record.result = "fail"; at; reason } )

let series t = t.series

let start t record ~checkpoint (port, watch) =
  Daemon_process.start ?watch ~flags:t.flags ~daemon:t.daemon ~target:t.target
    ~port
    ~wire_log:(Run_record.path record "wire.jsonl")
    ~out_file:(Run_record.path record "daemon.out")
    ~checkpoint ()

(* The ports the last daemon bound, else the asked ones (0: any); the asked
   ones when those are taken now. *)
let start_sticky t record ~checkpoint =
  let asked = (t.port, t.watch) in
  let again =
    match !(t.bound) with
    | None -> asked
    | Some (port, page) ->
        let keep (w : Daemon_process.watch) =
          { w with port = Option.value page ~default:w.port }
        in
        (port, Option.map keep t.watch)
  in
  match start t record ~checkpoint again with
  | Error _ when again <> asked -> start t record ~checkpoint asked
  | started -> started

(* Prints the page's URLs when they are new: at the first run, or when the
   last run's ports were taken. *)
let announce t (daemon : Daemon_process.t) =
  let bound = Some (daemon.port, daemon.watch_port) in
  (match (t.watch, daemon.watch_port) with
  | Some w, Some port when !(t.bound) <> bound ->
      Watch_urls.print ~listen:w.listen ~token:w.token ~port
  | _ -> ());
  t.bound := bound

(* A stop asked while no daemon ran (between checkpoints, or with no watch
   page to tell the program): no next daemon, and the series ends. *)
let stopped : Daemon_run.failed =
  { at = "stop"; reason = "stopped (gamepilot stop)"; repeats = true }

let with_daemon t ~failed (run : Run_record.run) ~n body =
  Series_watch.run_started t.watched run ~n;
  if Daemon_process.stop_asked t.target then failed stopped
  else
    Daemon_run.with_daemon ~failed
      (start_sticky t run.record ~checkpoint:run.checkpoint) (fun daemon ->
        announce t daemon;
        body daemon)

let finish t ~runs_dir run ~summary ending =
  Daemon_run.finish ~runs_dir run ~summary ending;
  Series_watch.run_ended t.watched run ending

let viewport_of_flags flags =
  let rec go acc = function
    | "--viewport" :: v :: rest -> go (Some v) rest
    | _ :: rest -> go acc rest
    | [] -> acc
  in
  go None flags

let record_of_flags flags =
  let rec go acc = function
    | "--no-record" :: rest -> go Wire.Hello_run.No_record rest
    | "--record" :: rest -> go Wire.Hello_run.Frames rest
    | "--record-on-input" :: rest -> go Wire.Hello_run.On_input rest
    | _ :: rest -> go acc rest
    | [] -> acc
  in
  go Wire.Hello_run.Frames flags

let keepawake_of_parts secs key =
  match (secs, key) with
  | None, None -> None
  | _ ->
      let seconds =
        Option.value secs
          ~default:Console_claim.Keepawake_toggle.default_seconds
      in
      let key =
        Option.value key ~default:Console_claim.Keepawake_toggle.default_key
      in
      Some { Wire.Keepawake.seconds; key }

let parse_keepawake_secs prev v =
  Option.value (int_of_string_opt v) ~default:(-1) |> fun n ->
  if n >= 0 then Some n else prev

let keepawake_of_flags flags =
  let rec go secs key = function
    | "--keepawake" :: v :: rest -> go (parse_keepawake_secs secs v) key rest
    | "--keepawake-key" :: v :: rest -> go secs (Some v) rest
    | _ :: rest -> go secs key rest
    | [] -> keepawake_of_parts secs key
  in
  go None None flags

let run_attached t (session : Daemon_process.attached) ~failed
    (run : Run_record.run) ~n ~log body =
  Series_watch.run_started t.watched run ~n;
  if Daemon_process.stop_asked t.target then failed stopped
  else
    Daemon_run.run_attached
      ?viewport:(viewport_of_flags t.flags)
      ?keepawake:(keepawake_of_flags t.flags)
      ~record:(record_of_flags t.flags) ~failed ~dir:run.record.dir
      ~checkpoint:run.checkpoint ~session (body ~log)

let run_live_in ~failed (run : Run_record.run) ~log body
    (daemon : Daemon_process.t) =
  Daemon_run.run_live ~failed ~dir:run.record.dir ~port:daemon.port (body ~log)

let run_on_target t ~failed run ~n ~log body =
  match Daemon_process.target_session t.target with
  | Some session -> run_attached t session ~failed run ~n ~log body
  | None -> with_daemon t ~failed run ~n (run_live_in ~failed run ~log body)

let run_in t ~runs_dir ~failed ~ending ~banner (run : Run_record.run) ~n body =
  let log, close = Run_record.run_log run.record in
  let outcome =
    Fun.protect ~finally:close (fun () ->
        log banner;
        run_on_target t ~failed run ~n ~log body)
  in
  let summary, run_ending = ending outcome in
  finish t ~runs_dir run ~summary run_ending;
  outcome

let with_record body record ~log backend = body ~log record backend

let start_and_run t ?attempt ?events ~runs_dir ~checkpoint ~mode ~n ~failed
    ~ending ~banner body =
  let ( let* ) = Result.bind in
  let* run =
    Run_record.start ?attempt ?events ~runs_dir t.series.info ~checkpoint ~mode
  in
  let outcome =
    run_in t ~runs_dir ~failed ~ending ~banner run ~n
      (with_record body run.record)
  in
  Ok (run.record, outcome)

let finished t ~passed = Series_watch.finished t.watched ~passed

type close_game_action = Close_game | Skip_failed_run | No_close

let close_game_action ~close_game ~backend ~passed =
  match (close_game, backend, passed) with
  | true, Daemon_process.Switch _, true -> Close_game
  | true, Daemon_process.Switch _, false -> Skip_failed_run
  | false, _, _ | true, Daemon_process.Mgba _, _ -> No_close

let run_ephemeral_own t ~folder ~checkpoint ~failed body =
  let file name = Filename.concat folder name in
  let started =
    Daemon_process.start
      ~flags:(t.flags @ [ "--no-record" ])
      ~daemon:t.daemon ~target:t.target ~port:0 ~wire_log:(file "wire.jsonl")
      ~out_file:(file "daemon.out") ~checkpoint ()
  in
  Daemon_run.with_daemon ~failed started (fun daemon ->
      Daemon_run.in_session ~failed ~dir:folder (fun () ->
          Live.run_with_backend ~port:daemon.port body))

let run_ephemeral_session t ~checkpoint body =
  let folder =
    Daemon_process.session_folder
      ~log_dir:(Filename.get_temp_dir_name ())
      checkpoint
  in
  let failed ({ reason; _ } : Daemon_run.failed) = Error reason in
  match Daemon_process.target_session t.target with
  | Some session ->
      Daemon_run.run_attached ~record:Wire.Hello_run.No_record ~failed
        ~dir:folder ~checkpoint ~session body
  | None -> run_ephemeral_own t ~folder ~checkpoint ~failed body

let close_game_now t ?tile () =
  let step (b : Wire.backend) =
    Switch.Console_park.park_and_close ~log:print_endline ~picture:b.viewport
      ?tile ()
  in
  match run_ephemeral_session t ~checkpoint:"close-game" step with
  | Ok () ->
      print_endline "[Close game] done";
      true
  | Error e ->
      print_endline ("[Close game] failed: " ^ e);
      false

let close_game_after_pass t ~close_game ?tile ~passed () =
  let backend = Daemon_process.target_backend t.target in
  match close_game_action ~close_game ~backend ~passed with
  | Close_game -> close_game_now t ?tile ()
  | Skip_failed_run ->
      print_endline
        "[Close game] skipped (run did not pass; keeping console state)";
      true
  | No_close -> true

let finish_series t ~close_game ?tile ~passed () =
  finished t ~passed;
  let closed = close_game_after_pass t ~close_game ?tile ~passed () in
  if passed && closed then 0 else 1
