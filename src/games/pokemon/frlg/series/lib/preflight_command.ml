(* gamepilot run PROGRAM|DIR/PLANS --preflight --from ID [--backend ...]

   The pre-flight of a save (Frlg_checkpoints.Preflight): back to the last save,
   then what the first checkpoint's plan needs read and printed as a table; exit
   1 on a mismatch or a need not read. It runs as a shadow plan
   (Frlg_checkpoints.Shadow_plan) in its own run folder ("<ID>-preflight"). *)

open Pokemon_engine
module Pf = Frlg_checkpoints.Preflight
module C = Frlg_checkpoints.Start_check

type setup = {
  states : string;
  runs_dir : string;
  daemon : string;
  target : Daemon_process.target;
  viewport : string option;
  home_tile : Switch.Home_screen.tile_color option;
  options : Run_options.t;
  info : Run_record.info;
  watch : Daemon_process.watch option;
  party_save : Census_cache.save option;
  full_party_read : bool;
}

let ( let* ) = Result.bind

let resolve_route ?route ~plan_dir options =
  match route with
  | Some _ as r -> r
  | None -> Plan_dir.route_of_options ~plan_dir options

(* The checkpoints a run covers: [from_id] through [to_id], or to the folder's
   end with no [to_id]. *)
let chain_ids ~route ~plan_dir ~from_id = function
  | None ->
      let* all = Plan_dir.checkpoint_ids_for ~route plan_dir in
      let* from_id = Plan_dir.resolve all from_id in
      Ok (Plan_dir.drop_until from_id all)
  | Some to_id ->
      Result.map
        (fun (r : Plan_dir.selection) -> r.selected)
        (Plan_dir.select_range_for ~route ~plan_dir ~from_id ~to_id)

let load_chain ~route ~options ~plan_dir ~from_id ~to_id =
  let* ids = chain_ids ~route ~plan_dir ~from_id to_id in
  let load ~plan_dir id = Plan_dir.load_plan ?route ~options ~plan_dir id in
  Result.map (fun plans -> (ids, plans)) (Plan_dir.load_all ~load ~plan_dir ids)

let chain_plans ?route ~options ~plan_dir ~from_id ~to_id () =
  let route = resolve_route ?route ~plan_dir options in
  Result.map snd (load_chain ~route ~options ~plan_dir ~from_id ~to_id)

let load_needs ?route ~options ~plan_dir ~to_id from_id =
  let route = resolve_route ?route ~plan_dir options in
  let* ids, plans = load_chain ~route ~options ~plan_dir ~from_id ~to_id in
  let* id, plan, rest =
    match (ids, plans) with
    | id :: _, p :: rest -> Ok (id, p, rest)
    | _ -> Error ("no checkpoint " ^ from_id)
  in
  let* before = Plan_dir.promised_before ?route ~options ~plan_dir id in
  let* stocks = Frlg_actions.Mart_plan.load () in
  let* needs = Pf.needs ~options stocks ~before plan in
  let* catchers = Pf.catchers rest in
  let* room = Frlg_checkpoints.Party_room.chain_need plans in
  Ok ((needs @ catchers, room), (id, plan))

let needs ?route ~options ~plan_dir ~to_id from_id =
  Result.map fst (load_needs ?route ~options ~plan_dir ~to_id from_id)

(* Back to what the save holds. *)
let reload setup ~picture ~expectation id log =
  match Daemon_process.target_backend setup.target with
  | Daemon_process.Mgba _ ->
      let path = Filename.concat setup.states (id ^ ".start.ss") in
      if not (Sys.file_exists path) then Error ("no start state " ^ path)
      else (
        ignore (Effects.load_state path);
        Ok ())
  | Switch _ ->
      let* () = Switch.Initial_screen.check ~log ~picture expectation in
      Result.map_error Failure.cause_to_string
        (Frlg_actions.Soft_reset.return_to_save ~log ())

let load_kept log path =
  match C.load_frame path with
  | Ok frame -> frame
  | Error e ->
      log ("[Preflight] " ^ e);
      None

(* The frame kept under the id, else the one kept at the plan's start (a
   renamed or split checkpoint's). *)
let kept setup id start log =
  match load_kept log (C.frame_file ~states:setup.states id) with
  | Some frame -> Some frame
  | None ->
      Option.bind (C.start_file ~states:setup.states start) (load_kept log)

let place setup id start log =
  let frame = C.read_frame () in
  match kept setup id start log with
  | Some reference ->
      Option.map (Frlg_readers.Start_frame.compare ~reference) frame
  | None -> None

let party_of (members : Room_policy.member list) =
  List.map
    (fun (m : Room_policy.member) ->
      if m.species = "?" then None else Some m.species)
    members

type verdict = Rows of Pf.row list | Stopped of string

type reads = {
  mutable place : Frlg_readers.Start_frame.difference option;
  mutable members : Room_policy.member list option;
  mutable observed : Pokemon_engine.Postcondition_check.observed option;
  mutable card : Frlg_readers.Trainer_card_front.t option;
  mutable verdict : verdict;
}

let action f : Pokemon_engine.Game.game_action = fun _ _ -> f ()

(* Back to the save: on a failure, its frame and the verdict. *)
let soft_reset setup ~picture record id reads log () =
  match
    reload setup ~picture ~expectation:Switch.Initial_screen.In_game_read_only
      id log
  with
  | Ok () -> Ok ()
  | Error e ->
      Daemon_run.save_failure ~log record ~save_states:false;
      reads.verdict <- Stopped ("could not return to the save: " ^ e);
      Error (Failure.cause ~repeats:true "not_back" e)

let read_of reads (o : Pokemon_engine.Postcondition_check.observed) =
  {
    Pf.observed = { o with party = Option.map party_of reads.members };
    place = reads.place;
    members = reads.members;
    card = reads.card;
  }

(* The table of what was read; a mismatch fails the step. *)
let judge record (needs, room) reads log () =
  match reads.observed with
  | None ->
      let why = "verdict before read_trainer_card" in
      reads.verdict <- Stopped why;
      Error (Failure.cause ~repeats:true "order" why)
  | Some o ->
      let read = read_of reads o in
      let rows = Pf.compare needs read @ [ Pf.room room read ] in
      reads.verdict <- Rows rows;
      if Pf.passed rows then Ok ()
      else (
        Daemon_run.save_failure ~log record ~save_states:false;
        Error (Failure.cause "mismatch" "the save does not hold what it needs"))

let read_party setup record reads log () =
  reads.members <-
    Party_upkeep.read ~log
      ~run:(Filename.basename record.Run_record.dir)
      ~use_kept:(not setup.full_party_read)
      setup.party_save;
  Ok ()

let read_trainer_card needs reads log () =
  let to_read = { (Pf.to_read needs) with party = None } in
  reads.observed <-
    Some (Frlg_checkpoints.Postcondition_reads.observe ~log to_read);
  if Pf.reads_card needs then
    reads.card <- Frlg_checkpoints.Postcondition_reads.trainer_card ~log;
  Ok ()

(* The shadow plan's steps (Frlg_checkpoints.Shadow_plan.preflight_steps). The
   party is read on its summaries (species, level, moves): the room and the
   field moves are judged on them. *)
let actions setup ~picture record id start ((needs, _) as all) reads log =
  [
    ("soft_reset", action (soft_reset setup ~picture record id reads log));
    ( "check_start",
      action (fun () ->
          reads.place <- place setup id start log;
          Ok ()) );
    ("read_party", action (read_party setup record reads log));
    ("read_trainer_card", action (read_trainer_card needs reads log));
    ("verdict", action (judge record all reads log));
  ]

let run_shadow setup ~picture record id start needs world reads log () =
  let plan =
    Frlg_checkpoints.Shadow_plan.plan ~id ~title:("pre-flight of " ^ id)
      Frlg_checkpoints.Shadow_plan.preflight_steps
  in
  match
    Frlg_checkpoints.Plan_watch.run_shadow ~mode:"preflight" ~log world plan
      (actions setup ~picture record id start needs reads)
  with
  | Ok () -> reads.verdict
  | Error f ->
      if reads.verdict = Stopped "" then Stopped (Failure.to_string f)
      else reads.verdict

(* The pre-flight as a plan through the checkpoint runner, on the page. *)
let session setup record id start needs world log (backend : Wire.backend) =
  let reads =
    {
      place = None;
      members = None;
      observed = None;
      card = None;
      verdict = Stopped "";
    }
  in
  Daemon_run.guard_session
    ~on_stop:(fun reason ->
      log ("[Preflight] " ^ reason);
      Stopped reason)
    ~on_raised:(fun e -> Stopped ("raised: " ^ Printexc.to_string e))
    (run_shadow setup ~picture:backend.viewport record id start needs world
       reads log)

(* The table (none when nothing was read), the verdict line, the result. *)
let ending_of id = function
  | Rows rows when Pf.passed rows ->
      ( Some (Pf.table rows),
        id ^ ": the save holds what it needs",
        Run_record.{ result = "pass"; at = ""; reason = "" } )
  | Rows rows ->
      ( Some (Pf.table rows),
        id ^ ": MISMATCH: not starting",
        { result = "fail"; at = "preflight"; reason = "mismatch" } )
  | Stopped why ->
      ( None,
        id ^ ": " ^ why,
        { result = "fail"; at = "preflight"; reason = why } )

let run_own_session setup record ~checkpoint ~failed body =
  let backend = Daemon_process.target_backend setup.target in
  let flags = Daemon_process.viewport_args backend setup.viewport in
  let path = Run_record.path record in
  let started =
    Daemon_process.start ?watch:setup.watch ~flags ~daemon:setup.daemon
      ~target:setup.target ~port:0 ~wire_log:(path "wire.jsonl")
      ~out_file:(path "daemon.out") ~checkpoint ()
  in
  Daemon_run.with_daemon ~failed started (fun d ->
      Daemon_run.run_live ~failed ~dir:record.dir ~port:d.port body)

let run_session setup record ~checkpoint ~failed body =
  match Daemon_process.target_session setup.target with
  | Some session ->
      Daemon_run.run_attached ?viewport:setup.viewport ~failed
        ~dir:record.Run_record.dir ~checkpoint ~session body
  | None -> run_own_session setup record ~checkpoint ~failed body

let with_run_log record ~finish body =
  let log, close = Run_record.run_log record and outcome = ref None in
  let run_body () = outcome := Some (body log) in
  Fun.protect
    ~finally:(fun () -> finish !outcome)
    (fun () -> Fun.protect ~finally:close run_body)

let failed_verdict ({ at; reason; _ } : Daemon_run.failed) =
  Stopped (if at = "session" then reason else at ^ ": " ^ reason)

let finish_run setup run from_id verdict =
  let table, line, ending = ending_of from_id verdict in
  Option.iter print_endline table;
  Printf.printf "[Preflight] %s\n%!" line;
  let summary =
    String.concat "\n" (Option.to_list table @ [ "PREFLIGHT " ^ line ])
  in
  Run_record.finish ~runs_dir:setup.runs_dir run ~summary ending;
  if ending.result = "pass" then 0 else 1

let run ?route ~plan_dir ~from_id ?to_id setup =
  let* needs, (id, plan) =
    load_needs ?route ~options:setup.options ~plan_dir ~to_id from_id
  in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let* run =
    Run_record.start ~runs_dir:setup.runs_dir setup.info ~checkpoint:id
      ~mode:"preflight"
  in
  let code = ref 1 in
  let finish outcome =
    code :=
      finish_run setup run id
        (Option.value outcome ~default:(Stopped "aborted"))
  in
  with_run_log run.record ~finish (fun log ->
      print_endline ("[Preflight] " ^ run.record.dir);
      run_session setup run.record ~checkpoint:id ~failed:failed_verdict
        (session setup run.record id plan.checkpoint.start needs world log));
  Ok !code
