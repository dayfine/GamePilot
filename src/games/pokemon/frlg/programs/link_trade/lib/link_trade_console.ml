open Live_run

let ( let* ) = Result.bind

type setup = {
  daemon : string;
  runs_dir : string;
  console_ids : string list;
  options : (string * string) list;
  slot_options : (string * (string * string) list) list;
  log : string -> unit;
}

let checkpoint_label = "frlg.link_trade"
let first_frame_ms = 10_000

let slot_options_of setup i slot =
  let own key =
    Option.value ~default:[] (List.assoc_opt key setup.slot_options)
  in
  let merged = setup.options @ own (string_of_int i) @ own slot in
  List.fold_left (fun acc (k, v) -> (k, v) :: List.remove_assoc k acc) [] merged
  |> List.rev

let backend_of_console (c : Console_config.console) =
  match c.backend with
  | Switch { serial; capture } ->
      Daemon_process.Switch { serial; frames = Daemon_process.Capture capture }
  | Mgba { port } -> Daemon_process.Mgba { port }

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

let watch setup : Daemon_process.watch =
  {
    listen = Watch_urls.default_listen ();
    port = 0;
    token = Watch_urls.new_token ();
    registry = Filename.concat setup.runs_dir ".watch";
  }

let slot_config setup i (role, (held : Multi_hold.held_slot)) =
  Multi_console_run.make_slot_config ~viewport:"nso-gba" ~watch:(watch setup)
    ~options:(slot_options_of setup i role)
    ~slot:role ~role ~target:held.target ()

let run_dir setup =
  let stamp = Run_record.now_ms () in
  Filename.concat setup.runs_dir (Printf.sprintf "link-trade-%d" stamp)

let watch_text (sd : Multi_console_run.slot_daemon) =
  match sd.daemon.watch_port with
  | Some p -> Printf.sprintf ", watch port %d" p
  | None -> ""

let first_frame () =
  Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
      Effects.await ~timeout_ms:first_frame_ms (fun _ -> true))

(* Phase up: each console's daemon answers with a frame. *)
let slot_up setup ~slot:(sd : Multi_console_run.slot_daemon) =
  match first_frame () with
  | Effects.Holds m ->
      setup.log
        (Printf.sprintf "[Up] %s: frame %d, daemon port %d%s" sd.config.slot
           m.seq sd.daemon.port (watch_text sd));
      Ok ()
  | Effects.Timeout -> Error (sd.config.slot ^ ": no frame from the console")

let checkpoint_options setup slot console_id :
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
    log = (fun line -> setup.log (Printf.sprintf "[%s] %s" slot line));
  }

let desk_start places opts =
  match List.assoc_opt "town" opts with
  | None ->
      Error
        "start=door needs a town per console (--slot-options left:town=TOWN)"
  | Some town ->
      let* place =
        Frlg_places.Place_table.find places (Desk_walk.place_name town)
      in
      Ok (Desk_walk.start_of_place place)

(* Phase desk: each console from its Center's door to the Direct Corner, or
   with start=desk only the column check at the counter. *)
let slot_desk setup ~world ~places ~console_of
    ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let options = checkpoint_options setup slot (console_of slot) in
  let steps = Desk_walk_steps.make ~world ~options in
  let* () =
    match List.assoc_opt "start" setup.options with
    | Some "desk" ->
        Desk_walk_steps.with_probes (fun () -> Desk_walk.settle steps)
    | _ ->
        let* start = desk_start places sd.config.options in
        Desk_walk_steps.with_probes (fun () -> Desk_walk.walk steps start)
  in
  setup.log (Printf.sprintf "[Desk] %s: facing the Direct Corner" slot);
  Ok ()

let phase setup ctx name body =
  setup.log ("[Phase] " ^ name);
  let steps =
    Multi_console_run.live_runner_steps ~daemon:setup.daemon
      ~checkpoint:checkpoint_label ()
  in
  Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Fail_fast
    (fun ~scope:_ ~slot -> body ~slot)
  |> Multi_console.all_ok |> Result.map ignore

let option setup key = List.assoc_opt key setup.options

let walk_to_desk setup ctx ~console_of =
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let* places = Frlg_places.Place_table.load () in
  phase setup ctx "desk" (slot_desk setup ~world ~places ~console_of)

(* Phase save: each game saved where it stands (the Direct Corner, or the
   Center's door after the trades), so a later run starts there. *)
let slot_save setup ~where ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let log line = setup.log (Printf.sprintf "[%s] %s" slot line) in
  match Frlg_actions.Game_save.save_game ~log () with
  | Ok () ->
      setup.log (Printf.sprintf "[Save] %s: saved at %s" slot where);
      Ok ()
  | Error cause ->
      Error
        (Printf.sprintf "%s: save failed: %s" slot
           (Pokemon_engine.Failure.cause_to_string cause))

let save_at_desk setup ctx =
  match option setup "save_at_desk" with
  | Some "true" ->
      phase setup ctx "save" (slot_save setup ~where:"the Direct Corner")
  | _ -> Ok ()

(* Phase door: from below the Trade Center's door out of the Center. *)
let slot_door setup ~slot:(sd : Multi_console_run.slot_daemon) =
  let slot = sd.config.slot in
  let log line = setup.log (Printf.sprintf "[%s] %s" slot line) in
  let* () =
    Desk_walk_steps.with_door_probes (fun () ->
        Door_walk.walk (Desk_walk_steps.door_steps ~log))
  in
  setup.log (Printf.sprintf "[Door] %s: outside the Center's door" slot);
  Ok ()

let back_to_door setup ctx =
  let* () = phase setup ctx "door" (slot_door setup) in
  phase setup ctx "save" (slot_save setup ~where:"the Center's door")

let trade setup ctx =
  let* plan = Trade_plan.of_raw_options setup.options in
  let steps =
    Multi_console_run.live_runner_steps ~daemon:setup.daemon
      ~checkpoint:checkpoint_label ()
  in
  let* summary = Live_link_trade.run_on_consoles ~steps ctx plan in
  setup.log
    (Printf.sprintf "[Trade] %d trades, %d evolutions left, %d right"
       summary.trades_completed summary.left_evolutions summary.right_evolutions);
  Ok ()

let body setup ~console_of (ctx : Multi_console_run.context) =
  setup.log ("[Run] folder " ^ ctx.folder.dir);
  let* () = phase setup ctx "up" (slot_up setup) in
  let* () = walk_to_desk setup ctx ~console_of in
  let* () = save_at_desk setup ctx in
  match option setup "stop_at" with
  | Some "desk" ->
      setup.log "[Run] stop_at=desk: both consoles at the Direct Corner";
      Ok ()
  | _ ->
      let* () = trade setup ctx in
      back_to_door setup ctx

let held_run setup roles_consoles held =
  let slots =
    List.mapi
      (fun i pair -> slot_config setup i pair)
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
  Multi_console_run.with_run ~steps ~dir:(run_dir setup) ~slots
    (body setup ~console_of)

(* The trades asked for, checked before a console is taken: a schedule the
   planner refuses must not cost the walk to the desk. *)
let check_trades setup =
  match option setup "stop_at" with
  | Some "desk" -> Ok ()
  | _ -> Result.map ignore (Trade_plan.of_raw_options setup.options)

let run setup =
  let* _checked =
    Run_options.check Frlg_actions.Link_trade_options.decls setup.options
  in
  let* () = check_trades setup in
  let* table = Console_config.load () in
  let* consoles = lookup_all table setup.console_ids in
  let* roles_consoles = zip_roles Link_trade.roles consoles in
  let requests =
    List.map
      (fun (role, c) ->
        ({ slot = role; backend = backend_of_console c }
          : Multi_hold.slot_request))
      roles_consoles
  in
  Result.join
    (Multi_hold.with_targets ~consoles:table requests ~kind:Run
       ~id:(Console_hold.run_id checkpoint_label)
       ~busy:(fun e -> Error ("console busy: " ^ e))
       (held_run setup roles_consoles))
