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

let rec parse flags = function
  | [] -> Ok flags
  | "--state" :: s :: rest -> parse { flags with state = Some s } rest
  | "--port" :: p :: rest -> (
      match int_of_string_opt p with
      | Some port -> parse { flags with port } rest
      | None -> Error ("bad --port " ^ p))
  | "--log" :: f :: rest -> parse { flags with log_file = Some f } rest
  | "--party" :: p :: rest -> parse { flags with party = p } rest
  | "--center" :: t :: rest -> parse { flags with center = Some t } rest
  | "--walk" :: rest -> parse { flags with walk = true } rest
  | "--end-check-only" :: rest ->
      parse { flags with end_check_only = true } rest
  | "--grind-battles" :: n :: rest -> (
      match int_of_string_opt n with
      | Some cap when cap > 0 -> parse { flags with grind_cap = Some cap } rest
      | _ -> Error ("bad --grind-battles " ^ n))
  | a :: _ -> Error ("unknown argument " ^ a)

(* Every story line to stdout and, with --log, to the file. *)
let logger = function
  | None -> print_endline
  | Some path ->
      let out = open_out path in
      at_exit (fun () -> close_out out);
      fun line ->
        print_endline line;
        output_string out (line ^ "\n");
        flush out

(* The command takes no --options. *)
let program_options = Run_options.none

let options flags : Frlg_checkpoints.Checkpoint_run.options =
  {
    state = flags.state;
    party =
      (if flags.party = "" then None
       else Some (Frlg_actions.Party_roster.of_string flags.party));
    center = flags.center;
    grind_cap = flags.grind_cap;
    gait = (if flags.walk then Walking else Running);
    end_check_only = flags.end_check_only;
    program_options;
    default_frame_model = Frlg_actions.Wild_rng_plan.default_frame_model;
    rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
    console_id = None;
    open_stage = Living_dex_need.of_console None;
    log = logger flags.log_file;
  }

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
  Ok (plan, world, { (options flags) with console_id })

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

(* Runs the checkpoint under [handle], [after] its result in the session;
   the outcome's line (printed) and exit code. *)
let with_backend_frame_model options = function
  | None -> options
  | Some kind ->
      let default_frame_model =
        Frlg_actions.Wild_rng_plan.frame_model_for_backend kind
      in
      { options with Frlg_checkpoints.Checkpoint_run.default_frame_model }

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

let run_prepared ~after plan world options backend_kind =
  let options = with_backend_frame_model options backend_kind in
  let result =
    Result.bind (check_console plan options) (fun () ->
        Frlg_checkpoints.Plan_watch.run ~mode:"single" options world plan)
  in
  after result;
  result

let run_with ?(after = ignore) ?console_id handle plan_file flags =
  match prepare ?console_id plan_file flags with
  | Error e -> ("checkpoint: " ^ e, 2)
  | Ok (plan, world, options) ->
      let body = run_prepared ~after plan world options in
      let line, code = outcome handle body in
      print_endline line;
      (line, code)

let label plan_file =
  let base = Filename.basename plan_file in
  Option.value
    (Filename.chop_suffix_opt ~suffix:".plan.json" base)
    ~default:(Filename.remove_extension base)

let live_handle port f =
  Live.run_with_backend ~port (fun (b : Wire.backend) -> f (Some b.kind))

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
  let* console_id, args = console_flag args in
  let* flags = parse defaults args in
  let* log = Replay.log_of_file wirelog in
  Ok (snd (run_with ?console_id (replay_handle log) plan_file flags))
