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
      (** The console, its claim held by the command (Console_hold). *)
  viewport : string option;
      (** The Switch daemon's --viewport: the program's
          (Program_registry.check_viewport). *)
  home_tile : Switch.Home_screen.tile_color option;
  options : Run_options.t;
  info : Run_record.info;
  watch : Daemon_process.watch option;
  party_save : Census_cache.save option;
      (** The console's save, whose kept party (Party_upkeep) the party read
          uses and keeps; [None] on mGBA. *)
  full_party_read : bool;
      (** --full-party-read: read every member, the kept party unused. *)
}

let ( let* ) = Result.bind

(* The checkpoints a run covers: [from_id] through [to_id], or to the folder's
   end with no [to_id]. *)
let chain_ids ~plan_dir ~from_id = function
  | None ->
      Result.map
        (Plan_dir.drop_until from_id)
        (Plan_dir.checkpoint_ids plan_dir)
  | Some to_id ->
      Result.map
        (fun (r : Plan_dir.selection) -> r.selected)
        (Plan_dir.select_range ~plan_dir ~from_id ~to_id)

let chain_plans ~plan_dir ~from_id ~to_id =
  let* ids = chain_ids ~plan_dir ~from_id to_id in
  List.fold_left
    (fun acc id ->
      let* acc = acc in
      let* p = Plan_dir.load_plan ~plan_dir id in
      Ok (acc @ [ p ]))
    (Ok []) ids

let needs ~options ~plan_dir ~to_id from_id =
  let* plan = Plan_dir.load_plan ~plan_dir from_id in
  let* before = Plan_dir.promised_before ~plan_dir from_id in
  let* stocks = Frlg_actions.Mart_plan.load () in
  let* plans = chain_plans ~plan_dir ~from_id ~to_id in
  let* needs = Pf.needs ~options stocks ~before plan in
  (* A later catch's catcher: no checkpoint before it trains one. *)
  let* catchers = Pf.catchers (match plans with _ :: l -> l | [] -> []) in
  let* room = Frlg_checkpoints.Party_room.chain_need plans in
  Ok (needs @ catchers, room)

exception Not_back of string

(* Back to what the save holds. *)
let reload setup ~picture ~expectation id log =
  match Daemon_process.target_backend setup.target with
  | Daemon_process.Mgba _ ->
      let path = Filename.concat setup.states (id ^ ".start.ss") in
      if Sys.file_exists path then ignore (Effects.load_state path)
      else raise (Not_back ("no start state " ^ path))
  | Switch _ -> (
      match Switch.Initial_screen.check ~log ~picture expectation with
      | Error e -> raise (Not_back e)
      | Ok () -> (
          match Frlg_actions.Soft_reset.return_to_save ~log () with
          | Ok () -> ()
          | Error c -> raise (Not_back (Failure.cause_to_string c))))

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

(* The party is read on its summaries (species, level, moves): the room and
   the field moves are judged on them. *)
let without_party (p : Pokemon_engine.Postconditions.t) =
  { p with party = None }

let party_of (members : Room_policy.member list) =
  List.map
    (fun (m : Room_policy.member) ->
      if m.species = "?" then None else Some m.species)
    members

(* The frame where the pre-flight stopped; a refusal is logged, not fatal. *)
let save_failure record log =
  match Effects.save_frame (Run_record.path record "failure.png") with
  | (_ : int) -> log "[Preflight] saved failure.png"
  | exception Effects.Rpc_error e ->
      log ("[Preflight] could not save failure.png: " ^ e.message)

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
  | () -> Ok ()
  | exception Not_back e ->
      save_failure record log;
      reads.verdict <- Stopped ("could not return to the save: " ^ e);
      Error (Failure.cause ~repeats:true "not_back" e)

(* The table of what was read; a mismatch fails the step. *)
let judge record (needs, room) reads log () =
  let read =
    {
      Pf.observed =
        (match reads.observed with
        | Some o -> { o with party = Option.map party_of reads.members }
        | None -> invalid_arg "verdict before read_trainer_card");
      place = reads.place;
      members = reads.members;
      card = reads.card;
    }
  in
  let rows = Pf.compare needs read @ [ Pf.room room read ] in
  reads.verdict <- Rows rows;
  if Pf.passed rows then Ok ()
  else (
    save_failure record log;
    Error (Failure.cause "mismatch" "the save does not hold what it needs"))

let check_start setup id start reads log () =
  reads.place <- place setup id start log;
  Ok ()

let read_party setup record reads log () =
  reads.members <-
    Party_upkeep.read ~log
      ~run:(Filename.basename record.Run_record.dir)
      ~use_kept:(not setup.full_party_read)
      setup.party_save;
  Ok ()

let read_trainer_card needs reads log () =
  reads.observed <-
    Some
      (Frlg_checkpoints.Postcondition_reads.observe ~log
         (without_party (Pf.to_read needs)));
  if Pf.reads_card needs then
    reads.card <- Frlg_checkpoints.Postcondition_reads.trainer_card ~log;
  Ok ()

(* The shadow plan's steps (Frlg_checkpoints.Shadow_plan.preflight_steps). The
   party is read on its summaries (species, level, moves): the room and the
   field moves are judged on them. *)
let actions setup ~picture record id start ((needs, _) as all) reads log =
  [
    ("soft_reset", action (soft_reset setup ~picture record id reads log));
    ("check_start", action (check_start setup id start reads log));
    ("read_party", action (read_party setup record reads log));
    ("read_trainer_card", action (read_trainer_card needs reads log));
    ("verdict", action (judge record all reads log));
  ]

let shadow_plan id =
  Frlg_checkpoints.Shadow_plan.plan ~id ~title:("pre-flight of " ^ id)
    Frlg_checkpoints.Shadow_plan.preflight_steps

(* The pre-flight as a plan through the checkpoint runner, on the page. *)
let session setup record id start needs world log (backend : Wire.backend) =
  let picture = backend.viewport in
  let reads =
    {
      place = None;
      members = None;
      observed = None;
      card = None;
      verdict = Stopped "";
    }
  in
  match
    Frlg_checkpoints.Plan_watch.run_shadow ~mode:"preflight" ~log world
      (shadow_plan id)
      (actions setup ~picture record id start needs reads)
  with
  | Ok () -> reads.verdict
  | Error f -> (
      match reads.verdict with
      | Stopped "" -> Stopped (Failure.to_string f)
      | v -> v)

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

let with_daemon setup record id body =
  match
    Daemon_process.start ?watch:setup.watch
      ~flags:
        (Daemon_process.viewport_args
           (Daemon_process.target_backend setup.target)
           setup.viewport)
      ~daemon:setup.daemon ~target:setup.target ~port:0
      ~wire_log:(Run_record.path record "wire.jsonl")
      ~out_file:(Run_record.path record "daemon.out")
      ~checkpoint:id ()
  with
  | Error e -> Stopped ("daemon: " ^ e)
  | Ok daemon ->
      Fun.protect
        ~finally:(fun () -> Daemon_process.stop daemon)
        (fun () -> body daemon)

let in_daemon setup record id start needs world log (d : Daemon_process.t) =
  match
    Live.run_with_backend ~port:d.port
      (session setup record id start needs world log)
  with
  | verdict -> verdict
  | exception Effects.Disconnected e -> Stopped ("disconnected: " ^ e)

let run ~plan_dir ~from_id ?to_id setup =
  let* needs = needs ~options:setup.options ~plan_dir ~to_id from_id in
  let* plan = Plan_dir.load_plan ~plan_dir from_id in
  let start = plan.checkpoint.start in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let* run =
    Run_record.start ~runs_dir:setup.runs_dir setup.info ~checkpoint:from_id
      ~mode:"preflight"
  in
  let record = run.record in
  let log, close = Run_record.run_log record in
  print_endline ("[Preflight] " ^ record.dir);
  let verdict =
    with_daemon setup record from_id
      (in_daemon setup record from_id start needs world log)
  in
  let table, line, ending = ending_of from_id verdict in
  Option.iter print_endline table;
  Printf.printf "[Preflight] %s\n%!" line;
  close ();
  let summary =
    String.concat "\n" (Option.to_list table @ [ "PREFLIGHT " ^ line ])
  in
  Run_record.finish ~runs_dir:setup.runs_dir run ~summary ending;
  Ok (if ending.result = "pass" then 0 else 1)
