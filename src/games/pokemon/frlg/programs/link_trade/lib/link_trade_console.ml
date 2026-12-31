open Live_run
module Setup = Link_trade_setup

let ( let* ) = Result.bind

(* A run once its folder is made: the command line, its log also in the
   folder's story.log, and the watch pages. *)
type started = { setup : Setup.t; report : Trade_report.t }

let checkpoint_label = "frlg.link_trade"
let first_frame_ms = 10_000

let rec zip_roles roles consoles =
  match (roles, consoles) with
  | [], [] -> Ok []
  | role :: roles, c :: consoles ->
      let* rest = zip_roles roles consoles in
      Ok ((role, c) :: rest)
  | _ ->
      Error
        (Printf.sprintf "frlg.link_trade needs %d consoles (%s)"
           (List.length Link_trade.roles)
           (String.concat ", " Link_trade.roles))

let lookup_all table ids =
  List.fold_right
    (fun id acc ->
      let* rest = acc in
      let* c = Console_config.lookup table id in
      Ok (c :: rest))
    ids (Ok [])

let watch (setup : Setup.t) : Daemon_process.watch =
  {
    listen = Watch_urls.default_listen ();
    port = 0;
    token = Watch_urls.new_token ();
    registry = Filename.concat setup.runs_dir ".watch";
  }

let slot_config (setup : Setup.t) (role, (held : Multi_hold.held_slot)) =
  Multi_console_run.make_slot_config ~viewport:"nso-gba" ~watch:(watch setup)
    ~options:setup.options ~slot:role ~role ~target:held.target ()

let watch_text (sd : Multi_console_run.slot_daemon) =
  match sd.daemon.watch_port with
  | Some p -> Printf.sprintf ", watch port %d" p
  | None -> ""

let first_frame () =
  Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
      Effects.await ~timeout_ms:first_frame_ms (fun _ -> true))

(* Phase up: each console's daemon answers with a frame. *)
let slot_up run ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let shown (m : Effects.measurements) =
    Trade_report.log run.report ~slot
      (Printf.sprintf "[Up] frame %d, daemon port %d%s" m.seq sd.daemon.port
         (watch_text sd))
  in
  let up () =
    match first_frame () with
    | Effects.Holds m -> Ok (shown m)
    | Effects.Timeout -> Error (slot ^ ": no frame from the console")
  in
  Trade_report.step run.report ~slot "up" up

let checkpoint_options run slot console_id :
    Frlg_checkpoints.Checkpoint_run.options =
  {
    state = None;
    party = None;
    center = None;
    grind_cap = None;
    gait = Walking;
    end_check_only = false;
    open_stage = (fun _ -> Ok None);
    program_options = Run_options.none;
    default_frame_model = "switch";
    rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
    console_id = Some console_id;
    log = Trade_report.log run.report ~slot;
  }

(* Phase desk: each console from its Center's door to the Direct Corner, or
   with start=desk only the column check at the counter. *)
let slot_desk run ~world ~starts ~console_of
    ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let options = checkpoint_options run slot (console_of slot) in
  let steps = Desk_walk_steps.make ~world ~options in
  Trade_report.step run.report ~slot "desk" (fun () ->
      Desk_walk_steps.with_probes (fun () ->
          match List.assoc_opt slot starts with
          | None -> Desk_walk.settle steps
          | Some start -> Desk_walk.walk steps start))

let phase run ctx name body =
  run.setup.log ("[Phase] " ^ name);
  let steps =
    Multi_console_run.live_runner_steps ~daemon:run.setup.daemon
      ~checkpoint:checkpoint_label ()
  in
  Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Fail_fast
    (fun ~scope:_ ~slot ->
      let result = body ~slot in
      Result.iter_error
        (Trade_report.fail_slot run.report ~slot:slot.config.slot)
        result;
      result)
  |> Multi_console.all_ok |> Result.map ignore

let walk_to_desk run ctx ~starts ~console_of =
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  phase run ctx "desk" (slot_desk run ~world ~starts ~console_of)

(* Step [id]: each game saved where it stands (the Direct Corner, or the
   Center's door after the trades), so a later run starts there. *)
let slot_save run id ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let log = Trade_report.log run.report ~slot in
  let why cause =
    Printf.sprintf "%s: save failed: %s" slot
      (Pokemon_engine.Failure.cause_to_string cause)
  in
  let save () =
    Result.map_error why (Frlg_actions.Game_save.save_game ~log ())
  in
  Trade_report.step run.report ~slot id save

let save_at_desk run ctx =
  if Setup.saves_at_desk run.setup then
    phase run ctx "save" (slot_save run "save_at_desk")
  else Ok ()

(* Phase door: from below the Trade Center's door out of the Center. *)
let slot_door run ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let log = Trade_report.log run.report ~slot in
  Trade_report.step run.report ~slot "door" (fun () ->
      Desk_walk_steps.with_door_probes (fun () ->
          Door_walk.walk (Desk_walk_steps.door_steps ~log)))

let back_to_door run ctx =
  let* () = phase run ctx "door" (slot_door run) in
  phase run ctx "save" (slot_save run "save")

let trade run ctx plan =
  let setup = run.setup in
  let steps =
    Multi_console_run.live_runner_steps ~daemon:setup.daemon
      ~checkpoint:checkpoint_label ()
  in
  let* summary =
    Live_link_trade.run_on_consoles ~report:run.report ~steps ctx plan
  in
  setup.log (Printf.sprintf "[Trade] %d trades done" summary.trades_completed);
  Ok ()

let body run (asked : Setup.asked) ~console_of (ctx : Multi_console_run.context)
    =
  let* () = phase run ctx "up" (slot_up run) in
  let* () = walk_to_desk run ctx ~starts:asked.starts ~console_of in
  let* () = save_at_desk run ctx in
  match asked.plan with
  | None ->
      run.setup.log "[Run] stop_at=desk: both consoles at the Direct Corner";
      Ok ()
  | Some plan ->
      let* () = trade run ctx plan in
      back_to_door run ctx

let run_info (setup : Setup.t) slots : Run_record.info =
  let backend (s : Multi_console_run.slot_config) =
    match Daemon_process.target_backend s.target with
    | Daemon_process.Switch _ -> "switch"
    | _ -> "mgba"
  in
  {
    kind = Program;
    program = setup.program;
    from_id = "";
    to_id = "";
    backend = (match slots with s :: _ -> backend s | [] -> "");
    options = setup.options;
  }

let steps_of setup (plan : Trade_plan.t option) =
  let trades =
    Option.fold ~none:0
      ~some:(fun (p : Trade_plan.t) -> List.length p.steps)
      plan
  in
  Trade_report.step_ids ~stop_at_desk:(plan = None)
    ~save_at_desk:(Setup.saves_at_desk setup)
    ~trades

let held_run (setup : Setup.t) (asked : Setup.asked) roles_consoles held =
  let slots =
    List.map (slot_config setup)
      (List.combine (List.map fst roles_consoles) held)
  in
  let console_of slot =
    match List.assoc_opt slot roles_consoles with
    | Some (c : Console_config.console) -> c.id
    | None -> slot
  in
  let steps =
    Multi_console_run.live_runner_steps ~daemon:setup.daemon
      ~checkpoint:checkpoint_label ()
  in
  let* record =
    Trade_record.start ~runs_dir:setup.runs_dir ~log:setup.log
      (run_info setup slots)
      (steps_of setup asked.plan)
  in
  let run =
    {
      setup = { setup with log = Trade_record.log record };
      report = Trade_record.report record;
    }
  in
  Multi_console_run.with_run ~steps ~dir:(Trade_record.dir record) ~slots
    (body run asked ~console_of)
  |> Trade_record.finish record

let run (setup : Setup.t) =
  let* asked = Setup.check setup in
  let* table = Console_config.load () in
  let* consoles = lookup_all table setup.console_ids in
  let* roles_consoles = zip_roles Link_trade.roles consoles in
  let requests =
    List.map
      (fun (role, c) ->
        ({ slot = role; backend = Console_hold.backend_of_console c }
          : Multi_hold.slot_request))
      roles_consoles
  in
  Result.join
    (Multi_hold.with_targets ~consoles:table requests ~kind:Run
       ~id:(Console_hold.run_id checkpoint_label)
       ~busy:(fun e -> Error ("console busy: " ^ e))
       (held_run setup asked roles_consoles))
