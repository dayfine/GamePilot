(* One run of one checkpoint: a run folder, a daemon logging to it, the
   checkpoint through Frlg_checkpoints.Checkpoint_run, then the saves its outcome
   asks for while the session is open, and the run's summary and RESULTS.tsv
   row. A Stop pressed on the watch page is a failure that repeats, so the
   series stops too. *)

open Engine_run
open Pokemon_engine
open Checkpoints_series
include Live_checkpoint

let no_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let options setup ?picture cp log : Frlg_checkpoints.Checkpoint_run.options =
  let rng_reset_mode =
    match (setup.backend, picture) with
    | Switch _, Some picture ->
        let tile = Option.value ~default:no_tile setup.home_tile in
        Frlg_actions.Rng_reset.Switch { picture; tile }
    | Mgba _, _ | Switch _, None -> Frlg_actions.Rng_reset.Mgba
  in
  {
    (Plan_command.options { setup.common with log_file = None }) with
    (* Each checkpoint of the series reads its party: --party is only the
       first start's, for the Switch's start check (Console_session). *)
    party = None;
    program_options = cp.options;
    default_frame_model =
      (match setup.backend with Switch _ -> "switch" | Mgba _ -> "mgba");
    rng_reset_mode;
    console_id = setup.console_id;
    open_stage = Living_dex_need.of_console setup.console_id;
    state =
      (match setup.backend with
      | Mgba _ -> Some cp.start_state
      | Switch _ -> None);
    log;
  }

(* After a passing round of a repeating checkpoint: whether its goal holds. *)
let goal_after cp log =
  Option.map
    (fun (r : Plan.repeat) ->
      Frlg_checkpoints.Checkpoint_run.goal_holds ~log ~id:cp.id r.until)
    cp.plan.repeat

(* On mGBA, the state at each event's start (Event_state_files). *)
let keep_event_state setup cp log =
  match setup.backend with
  | Mgba _ ->
      Some (Event_state_files.keep ~states:setup.states ~checkpoint:cp.id ~log)
  | Switch _ -> None

let run_checkpoint setup ?picture ?assume_start ~unsaved_shiny cp watch log () =
  match
    Frlg_checkpoints.Checkpoint_run.run ?at:cp.at ?assume_start
      ?end_at:cp.end_at
      ~on_event:(Frlg_checkpoints.Plan_watch.on_event watch)
      ?on_saved:
        (Last_end.on_saved ~states:setup.states ~console_id:setup.console_id
           ~log setup.backend)
      ?from_event:cp.partial
      ?keep_event_state:(keep_event_state setup cp log)
      ~kept_party:(Party_upkeep.at_start setup cp)
      ~unsaved_shiny
      (options setup ?picture cp log)
      setup.world cp.plan
    |> Result.map (fun at -> (goal_after cp log, at))
  with
  | Ok (goal, at) -> (Passed { goal; at }, Console_runs.Passed)
  | Error failure ->
      (of_failure failure, Console_runs.outcome_of_failure failure.reason)

let on_stop watch log reason =
  log ("[Run] " ^ reason);
  let at = Option.value (Watch_report.current watch) ~default:"start" in
  (Failed { at; reason; repeats = true }, Console_runs.Stopped)

(* A run cut off by an error, such as a lost daemon: with a shiny not saved yet
   it is left as it is, since the next start's reload would lose it. *)
let on_raised unsaved_shiny e =
  let reason = Printexc.to_string e in
  match Frlg_actions.Unsaved_shiny.reason unsaved_shiny reason with
  | None ->
      ( Failed { at = "raised"; reason; repeats = false },
        Console_runs.Failed_event )
  | Some reason ->
      ( Failed { at = "raised"; reason; repeats = true },
        Console_runs.Needs_takeover )

(* The checkpoint, shown on the watch page as it runs; a Stop there ends it
   at the event it was in. With how it ended, for the console's steps. *)
let checkpoint_outcome setup ?picture ?assume_start cp log =
  let watch = Frlg_checkpoints.Plan_watch.create cp.plan.checkpoint in
  let unsaved_shiny = Frlg_actions.Unsaved_shiny.create () in
  Daemon_run.guard_session ~on_stop:(on_stop watch log)
    ~on_raised:(on_raised unsaved_shiny)
    (run_checkpoint setup ?picture ?assume_start ~unsaved_shiny cp watch log)

let frame_path setup id =
  Frlg_checkpoints.Start_check.frame_file ~states:setup.states id

(* The start frame kept under the checkpoint's id: none for a start anywhere
   outdoors, which looks different from each save. *)
let start_frame_path setup cp =
  match cp.plan.checkpoint.start with
  | Some (Anywhere _) -> None
  | Some (Grid _ | Zone _) | None -> Some (frame_path setup cp.id)

(* On the Switch: initial screen check and back to the last save (unless already
   at start), then the start check and the run. *)
(* Where the console's last save stands; an unreadable file is logged
   and taken as none. *)
let last_end setup log =
  match Last_end.load ~states:setup.states ~console_id:setup.console_id with
  | Ok at -> at
  | Error e ->
      log ("[Start] the last end did not read: " ^ e);
      None

let log_position log = function
  | Some at -> log ("[Start] reckoned at " ^ Pose.observed_to_string at)
  | None -> ()

(* After a pass saved on the console: its end, for the next run's start. *)
let write_last_end setup log at =
  match Last_end.write ~states:setup.states ~console_id:setup.console_id at with
  | Ok () -> ()
  | Error e -> log ("[Run] could not keep the last end: " ^ e)

let keep_last_end setup log at =
  match (setup.backend, at) with
  | Daemon_process.Switch _, Some _ when setup.save_after_pass ->
      write_last_end setup log at
  | _ -> ()

let console_run setup ~picture cp ~already_at_start log =
  let roster =
    Frlg_actions.Party_roster.(to_list (of_string setup.common.party))
  in
  let party = Console_session.start_party ~roster cp.before in
  let steps = Console_runs.before_run ~already_at_start in
  let last_end = if Option.is_some cp.at then None else last_end setup log in
  let start = cp.plan.checkpoint.start in
  match
    Console_session.before
      ~new_game:(Console_session.starts_new_game cp.plan)
      ~log ~picture ~home_tile:setup.home_tile
      ~keep_frames:(Console_start.keep_frames ~carried:cp.at ~last_end start)
      ~frame_path:(start_frame_path setup cp)
      ~start_path:
        (Frlg_checkpoints.Start_check.start_file ~states:setup.states
           cp.plan.checkpoint.start)
      ~steps party
  with
  | Error reason ->
      log ("[Console] " ^ reason);
      (Failed { at = "start"; reason; repeats = true }, Console_runs.Stopped)
  | Ok proven ->
      let at = Console_start.position ~carried:cp.at ~proven ~last_end in
      log_position log at;
      checkpoint_outcome setup ~picture ~assume_start:proven { cp with at } log

(* On the Switch, once the failure frame is saved: the steps after the run. *)
let console_after setup cp log (outcome, kind) =
  let steps =
    Console_runs.after_run ~save_after_pass:setup.save_after_pass kind
  in
  let next_frame = Option.map (frame_path setup) cp.next_from_end in
  match Console_session.after ~log ~next_frame steps with
  | Ok () -> outcome
  | Error reason -> Failed { at = "save"; reason; repeats = true }

(* On mGBA: the in-game save after a whole pass (--save-after-pass, the
   default), before its end state is kept, so the next start holds it. *)
let emulator_after setup cp log (outcome, kind) =
  let steps =
    Console_runs.after_emulator_run ~save_after_pass:setup.save_after_pass
      ~partial:(Option.is_some cp.partial)
      kind
  in
  match Console_session.after ~log ~next_frame:None steps with
  | Ok () -> outcome
  | Error reason -> Failed { at = "save"; reason; repeats = true }

(* In the session: the chain before and after this run, the checkpoint, then
   the outcome's saves. Each run has its own daemon, so each sends the chain
   for a page that is watching it. *)
let emulator_run setup cp log record =
  let path = Run_record.path record in
  let outcome = emulator_after setup cp log (checkpoint_outcome setup cp log) in
  (match outcome with
  | Failed _ -> Daemon_run.save_failure ~log record ~save_states:true
  | Passed _
    when Event_range.keeps_end (partial_range cp) setup.policy
         || cp.plan.repeat <> None ->
      (* A round's end is the next round's start. *)
      Daemon_run.save ~log "end.ss" (fun () ->
          Effects.save_state (path "end.ss"))
  | Passed _ -> ());
  outcome

let stop_if_licence_in_use ~picture ~log ~save_failure body =
  let on_stop reason =
    log ("[Run] " ^ reason);
    save_failure ();
    Failed { at = "console steps"; reason; repeats = true }
  in
  Daemon_run.guard_session ~on_stop
    ~on_raised:(fun e ->
      fst (on_raised (Frlg_actions.Unsaved_shiny.create ()) e))
    (fun () -> Switch.Licence_in_use.stop_when_shown ~picture body)

let switch_run setup ~picture cp ~already_at_start log record =
  let save_failure () =
    Daemon_run.save_failure ~log record ~save_states:false
  in
  stop_if_licence_in_use ~picture ~log ~save_failure (fun () ->
      let ((outcome, _) as ended) =
        console_run setup ~picture cp ~already_at_start log
      in
      (match outcome with Failed _ -> save_failure () | Passed _ -> ());
      console_after setup cp log ended)

let in_session setup cp ~already_at_start ~progress ~log record
    (backend : Wire.backend) =
  let log = Watch_report.log log in
  Effects.show_run (progress None);
  let outcome =
    match setup.backend with
    | Mgba _ -> emulator_run setup cp log record
    | Switch _ ->
        switch_run setup ~picture:backend.viewport cp ~already_at_start log
          record
  in
  Effects.show_run (progress (Some (trial outcome)));
  outcome

let capped_note setup cp =
  Run_line.capped_note ~grind_cap:setup.common.grind_cap cp.plan

(* " from #13 trade_chding to #14 exit_...", so a partial pass is never taken
   for a whole one. *)
let partial_note cp =
  match events cp with
  | None -> ""
  | Some (first, last) -> Printf.sprintf " from %s to %s (partial)" first last

let run_label cp n ~attempt =
  let unit_name = if cp.plan.repeat = None then "run" else "round" in
  Series_daemons.run_name ~unit_name ~attempts:(cp.plan.retries + 1) ~id:cp.id
    ~n ~attempt ()

let mode_name setup cp =
  match cp.partial with
  | Some _ -> Event_range.mode_name
  | None -> Checkpoint_trials.mode_to_string setup.mode

let ending_of setup cp name outcome =
  let name = name ^ partial_note cp in
  let cap = capped_note setup cp in
  match outcome with
  | Passed { goal; _ } ->
      Series_daemons.format_ending ~name
        ~suffix:(Run_line.goal_note goal ^ cap)
        (Ok ())
  | Failed { at; reason; _ } ->
      Series_daemons.format_ending ~name ~suffix:cap (Error (at, reason))

(* Attempt [attempt] of run [n] of [cp]: its folder and how it ended; [Error]
   when its folder could not be made. [progress] is the chain for the watch
   page before the attempt ([None]) and after it. *)
let run setup cp n ~attempt ~already_at_start ~progress =
  let attempts = cp.plan.retries + 1 in
  let name = run_label cp n ~attempt in
  let banner = Printf.sprintf "[Run] %s from %s" name cp.start_state in
  Series_daemons.start_and_run setup.daemons
    ?attempt:(if attempts > 1 then Some (attempt, attempts) else None)
    ?events:(events cp) ~runs_dir:setup.runs_dir ~checkpoint:cp.id
    ~mode:(mode_name setup cp) ~n ~failed ~ending:(ending_of setup cp name)
    ~banner
    (in_session setup cp ~already_at_start ~progress)
