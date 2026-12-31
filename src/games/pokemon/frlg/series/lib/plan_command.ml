(* gamepilot run --plan PLAN.json [--state FILE] [--port N] [--log FILE]
     [--party SPECIES,...] [--center TOWN] [--walk] [--end-check-only]
     [--grind-battles N] [--console ID]
   gamepilot replay checkpoint WIRELOG PLAN.json [the same flags]

   Runs one checkpoint of a FireRed plan through the checkpoint runner
   (Frlg_checkpoints.Checkpoint_run, where the flags are documented), in a run
   folder in --runs-dir ($GAMEPILOT_RUNS, Attached_run). *)

let ( let* ) = Result.bind

type flags = Pokemon_flags.checkpoint_flags = {
  state : string option;
  port : int;
  log_file : string option;
  party : string;
  center : string option;
  walk : bool;
  end_check_only : bool;
  grind_cap : int option;
}

let usage =
  "  gamepilot run --plan PLAN.json [--state FILE] [--port N] [--log FILE] \
   [--runs-dir DIR]\n\
  \      [--party SPECIES,...] [--center TOWN] [--walk] [--end-check-only]\n\
  \      [--grind-battles N] [--console ID]\n\
  \  gamepilot replay checkpoint WIRELOG PLAN.json [same flags]\n"

let defaults = Pokemon_flags.checkpoint_defaults

let party_members text =
  String.split_on_char ',' text
  |> List.map String.trim
  |> List.filter (fun s -> s <> "")

let parse_party text =
  match party_members text with
  | [] -> Ok None
  | members when List.length members > Frlg_actions.Action_args.party_slots ->
      Error
        (Printf.sprintf "bad --party %s: at most %d members" text
           Frlg_actions.Action_args.party_slots)
  | members -> Ok (Some (Frlg_actions.Party_roster.of_list members))

let series_of common : Pokemon_flags.series =
  { Pokemon_flags.series.game_defaults with common }

let common_only ({ common; make_room; full_party_read } : Pokemon_flags.series)
    =
  if make_room = None && not full_party_read then Some common else None

let switch flags name =
  Option.bind
    (Pokemon_flags.series.game_switch (series_of flags) name)
    common_only

let pokemon_valued flags name v =
  match Pokemon_flags.series.game_valued (series_of flags) name v with
  | Not_game_flag -> None
  | Bad_value e -> Some (Error e)
  | Parsed s ->
      Option.map
        (fun common ->
          let* _ = parse_party common.party in
          Ok common)
        (common_only s)

let valued flags name v =
  match name with
  | "--state" -> Some (Ok { flags with state = Some v })
  | "--port" -> (
      match int_of_string_opt v with
      | Some port -> Some (Ok { flags with port })
      | None -> Some (Error ("bad --port " ^ v)))
  | "--log" -> Some (Ok { flags with log_file = Some v })
  | _ -> pokemon_valued flags name v

let parse_valued flags name = function
  | [] -> Error ("unknown argument " ^ name)
  | v :: rest -> (
      match valued flags name v with
      | Some r -> Result.map (fun next -> (next, rest)) r
      | None -> Error ("unknown argument " ^ name))

let rec parse flags = function
  | [] -> Ok flags
  | name :: rest -> (
      match switch flags name with
      | Some next -> parse next rest
      | None ->
          let* next, tail = parse_valued flags name rest in
          parse next tail)

(* Every story line to stdout and, with --log, to the file, closed on exit. *)
let with_logger path body =
  match path with
  | None -> Ok (body print_endline)
  | Some path ->
      let* out = Repo_io.File_io.result (fun () -> open_out_bin path) in
      let log line =
        print_endline line;
        output_string out (line ^ "\n");
        flush out
      in
      let close () =
        ignore (Repo_io.File_io.result (fun () -> close_out out))
      in
      Ok (Fun.protect ~finally:close (fun () -> body log))

(* The command takes no --options. *)
let program_options = Run_options.none

let options ?(log = print_endline) flags :
    (Frlg_checkpoints.Checkpoint_run.options, string) result =
  let* party = parse_party flags.party in
  let opts : Frlg_checkpoints.Checkpoint_run.options =
    {
      state = flags.state;
      party;
      center = flags.center;
      grind_cap = flags.grind_cap;
      gait = (if flags.walk then Walking else Running);
      end_check_only = flags.end_check_only;
      program_options;
      default_frame_model = Frlg_actions.Wild_rng_plan.default_frame_model;
      rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
      console_id = None;
      open_stage = Living_dex_need.of_console None;
      log;
    }
  in
  Ok opts

(* --console ID: a configured console, its id kept; the other flags. *)
let console_flag args =
  let rec go kept = function
    | [] -> Ok (None, List.rev kept)
    | [ "--console" ] -> Error "--console needs a console id"
    | "--console" :: _ :: rest when List.mem "--console" rest ->
        Error "--console given twice"
    | "--console" :: id :: rest ->
        let* c = Console_config.resolve (Some id) in
        Ok (Some c.id, List.rev_append kept rest)
    | a :: rest -> go (a :: kept) rest
  in
  go [] args

let load_plan plan_file =
  let* plan = Frlg_checkpoints.Plan_file.load plan_file in
  let* () = Frlg_checkpoints.Checkpoint_run.check_plan plan in
  Ok (Frlg_actions.Hunt_time_limit.fill ~options:program_options plan)

let prepare ?console_id plan_file flags =
  let* plan = load_plan plan_file in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let* opts = options flags in
  Ok (plan, world, { opts with console_id })

(* The outcome's line and exit code. *)
let report = function
  | Ok () -> ("checkpoint: PASSED", 0)
  | Error failure ->
      ("checkpoint: FAILED " ^ Pokemon_engine.Failure.to_string failure, 1)

(* The checkpoint under [handle], its failures from the handler reported. *)
let outcome handle run =
  match Session_error.catch (fun () -> handle run) with
  | Ok result -> report result
  | Error (Divergence e) -> ("checkpoint: DIVERGED " ^ e, 1)
  | Error (Disconnected e) -> ("checkpoint: DISCONNECTED " ^ e, 1)
  | Error (Stop_requested reason) -> ("checkpoint: STOPPED " ^ reason, 1)
  | Error (Rpc_error { code; message; _ }) ->
      (Printf.sprintf "checkpoint: DAEMON ERROR %d %s" code message, 1)
  | Error (Protocol_error e) -> ("checkpoint: PROTOCOL ERROR " ^ e, 1)
  | Error (Connect_failed (e, f)) ->
      ( Printf.sprintf "checkpoint: CONNECT FAILED %s: %s" f
          (Unix.error_message e),
        1 )

let no_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let rng_reset_mode_for model (backend : Wire.backend) =
  if model = "switch" then
    Frlg_actions.Rng_reset.Switch { picture = backend.viewport; tile = no_tile }
  else Frlg_actions.Rng_reset.Mgba

(* Sets default_frame_model and rng_reset_mode from the connected backend. *)
let with_backend_frame_model (options : Frlg_checkpoints.Checkpoint_run.options)
    = function
  | None -> options
  | Some (backend : Wire.backend) ->
      let default_frame_model =
        Frlg_actions.Wild_rng_plan.frame_model_for_backend backend.kind
      in
      let rng_reset_mode = rng_reset_mode_for default_frame_model backend in
      { options with default_frame_model; rng_reset_mode }

(* On the Switch, an RNG action without the run's console, refused before any
   button. *)
let no_console (plan : Pokemon_engine.Plan.t) : Pokemon_engine.Failure.t =
  {
    checkpoint_id = plan.checkpoint.checkpoint_id;
    event_index = 0;
    event_id = "console";
    reason =
      Handler
        (Pokemon_engine.Failure.cause ~repeats:true "no_console"
           Frlg_actions.Checkpoint_rng_actions.no_console);
  }

let check_console plan (options : Frlg_checkpoints.Checkpoint_run.options) =
  if
    options.default_frame_model = "switch"
    && options.console_id = None
    && Frlg_actions.Checkpoint_rng_actions.runs_rng plan
  then Error (no_console plan)
  else Ok ()

let run_prepared ~after plan world options backend =
  let options = with_backend_frame_model options backend in
  let result =
    Result.bind (check_console plan options) (fun () ->
        Frlg_checkpoints.Plan_watch.run ~mode:"single" options world plan)
  in
  after result;
  result

(* Runs the checkpoint under [handle], [after] its result in the session;
   the outcome's line (printed) and exit code. *)
let run_with ?(after = ignore) ?console_id handle plan_file flags =
  let run () =
    let* plan, world, opts = prepare ?console_id plan_file flags in
    with_logger flags.log_file (fun log ->
        let body = run_prepared ~after plan world { opts with log } in
        let line, code = outcome handle body in
        print_endline line;
        (line, code))
  in
  match run () with Ok result -> result | Error e -> ("checkpoint: " ^ e, 2)

let label plan_file =
  let base = Filename.basename plan_file in
  Option.value
    (Filename.chop_suffix_opt ~suffix:".plan.json" base)
    ~default:(Filename.remove_extension base)

let live_handle port f =
  Live.run_with_backend ~port (fun (b : Wire.backend) -> f (Some b))

let replay_handle log f = Replay.run log (fun () -> f None)

(* On the daemon at --port, in a run folder of its own (Attached_run): its
   story log unless --log names another. [program_fields]: run.json's program
   fields for a plan folder. *)
let live ~program_fields plan_file args =
  let* runs_dir, args = Attached_run.runs_dir_flag args in
  let* console_id, args = console_flag args in
  let* flags = parse defaults args in
  let id = label plan_file in
  let* run =
    Attached_run.start ~runs_dir ~kind:Checkpoint
      ~program:(program_fields (Filename.dirname plan_file))
      ~label:id ~mode:"single" ()
  in
  let log_file =
    Some
      (Option.value flags.log_file
         ~default:(Run_record.path run.record "story.log"))
  in
  let after = function
    | Ok () -> ()
    | Error _ -> Attached_run.save_failure run.record
  in
  let line, code =
    Effects.with_run_folder run.record.dir (fun () ->
        run_with ~after ?console_id (live_handle flags.port) plan_file
          { flags with log_file })
  in
  Attached_run.finish ~runs_dir run ~line ~code;
  Ok code

let replay wirelog plan_file args =
  let* _, args = Attached_run.runs_dir_flag args in
  let* console_id, args = console_flag args in
  let* flags = parse defaults args in
  let* log = Replay.log_of_file wirelog in
  Ok (snd (run_with ?console_id (replay_handle log) plan_file flags))
