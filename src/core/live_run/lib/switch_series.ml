(* Shared Switch-only series plumbing: initial-screen check, in-game save
   reload, session guard, failure frame capture, run summary formatting, and
   Series_daemons lifecycle. *)

let ( let* ) = Result.bind

type reload_save =
  log:(string -> unit) -> picture:Wire.box -> (unit, string) result

type reload_game_steps = {
  park_and_close : unit -> (unit, string) result;
  start_game : unit -> (unit, string) result;
  enter_save : unit -> (unit, string) result;
}

let default_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let run_reload_steps ~log steps =
  log "[Reload] closing game from HOME";
  let* () = steps.park_and_close () in
  log "[Reload] relaunching game from HOME";
  let* () = steps.start_game () in
  log "[Reload] entering save from title screen";
  steps.enter_save ()

let reload_game_save ?(tile = default_tile) ?(game_slot = 0) ?(user_slot = 0)
    enter_save ~log ~picture =
  run_reload_steps ~log
    {
      park_and_close =
        (fun () -> Switch.Console_park.park_and_close ~log ~picture ~tile ());
      start_game =
        (fun () ->
          Switch.Game_entry.start_game ~log ~picture ~game_slot ~user_slot tile);
      enter_save = (fun () -> enter_save ~log ~picture);
    }

type check_game =
  log:(string -> unit) -> picture:Wire.box -> (unit, string) result

let ending_of ~result_of name outcome =
  Series_daemons.format_ending ~name (result_of outcome)

(* A retry reload follows a live attempt that may have ended on a black fade
   (e.g. a battle loss) and presses HOME to close the game anyway. *)
let check_initial_screen ~attempt ~already_at_start ~reload_save ~log ~picture
    expectation =
  match reload_save with
  | Some _ when attempt > 1 ->
      log "[Console] retrying after a reload (skipping initial-screen check)";
      Ok ()
  | Some _ ->
      Switch.Initial_screen.check ~log ~picture
        Switch.Initial_screen.In_game_or_home
  | None ->
      Switch.Initial_screen.check_unless_chained ~already_at_start ~log ~picture
        expectation

let fail_report ~failed report ~repeats ~at ~reason =
  Watch_report.end_run report ~passed:false;
  failed ~repeats ~at ~reason

(* The step before the body: a reload when given, else the running game's
   check on an attempt that does not follow a pass (a reload relaunches the
   game just closed, which a first attempt checked). *)
let step_before ~already_at_start ~check_game ~reload_save =
  match (reload_save, check_game) with
  | Some reload, _ -> Some ("reload", reload)
  | None, Some check when not already_at_start -> Some ("start", check)
  | None, _ -> None

let run_with_step ~failed ~step ~log ~picture report body =
  match step with
  | None -> body ()
  | Some (at, run) -> (
      match run ~log ~picture with
      | Ok () -> body ()
      | Error reason -> fail_report ~failed report ~repeats:true ~at ~reason)

let run_guarded_attempt ~failed ~attempt ~already_at_start ~log ~picture
    ~expectation ?check_game ?reload_save report body =
  let step = step_before ~already_at_start ~check_game ~reload_save in
  let fail = fail_report ~failed report in
  match
    check_initial_screen ~attempt ~already_at_start ~reload_save ~log ~picture
      expectation
  with
  | Error reason -> fail ~repeats:true ~at:"start" ~reason
  | Ok () ->
      Daemon_run.guard_session
        ~on_stop:(fun reason -> fail ~repeats:true ~at:"stopped" ~reason)
        ~on_raised:(fun e ->
          fail ~repeats:false ~at:"raised" ~reason:(Printexc.to_string e))
        (fun () -> run_with_step ~failed ~step ~log ~picture report body)

let run_guarded ~failed ~already_at_start ~log ~picture ~expectation ?check_game
    ?reload_save report body =
  run_guarded_attempt ~failed ~attempt:1 ~already_at_start ~log ~picture
    ~expectation ?check_game ?reload_save report body

let in_session ~attempt ~already_at_start ~expectation ?check_game ?reload_save
    ~create_report ~failed ~result_of body ~log record (backend : Wire.backend)
    =
  (* The picture's place in the frame; readers scale to game pixels by it. *)
  let picture = backend.viewport in
  let log = Watch_report.log log in
  let report = create_report () in
  let outcome =
    run_guarded_attempt ~failed ~attempt ~already_at_start ~log ~picture
      ~expectation ?check_game ?reload_save report (fun () ->
        body ~log ~backend report)
  in
  if Result.is_error (result_of outcome) then
    Daemon_run.save_failure ~log record ~save_states:false;
  outcome

let run_attempt ~daemons ~runs_dir ~checkpoint_id ?(mode = "testing") ~n
    ~attempt ?(banner_suffix = "") ~already_at_start ~expectation ?check_game
    ?reload_save ~create_report ~failed ~result_of body =
  let name = Series_daemons.run_name ~id:checkpoint_id ~n ~attempt () in
  let suffix =
    if banner_suffix <> "" then banner_suffix
    else if Option.is_some reload_save then " (after a reload)"
    else ""
  in
  let banner = "[Run] " ^ name ^ suffix in
  let of_runner ({ at; reason; repeats } : Daemon_run.failed) =
    failed ~repeats ~at ~reason
  in
  match
    Series_daemons.start_and_run daemons ~runs_dir ~checkpoint:checkpoint_id
      ~mode ~n ~failed:of_runner
      ~ending:(ending_of ~result_of name)
      ~banner
      (in_session ~attempt ~already_at_start ~expectation ?check_game
         ?reload_save ~create_report ~failed ~result_of body)
  with
  | Error reason -> failed ~repeats:true ~at:"run folder" ~reason
  | Ok (_, outcome) -> outcome

let run_series ~daemon ~runs_dir ~backend ~viewport ?program_flags ~daemon_flags
    ~port ~watch ~close_game ?(mode = "testing") ~info ~checkpoints body =
  let on_console target =
    let daemons =
      Series_daemons.create_for_runs ~daemon ~runs_dir ~target ~viewport
        ?program_flags ~daemon_flags ~port ~watch
        { info; mode; checkpoints }
    in
    let passed = body daemons in
    Series_daemons.finish_series daemons ~close_game ~passed ()
  in
  let id = Console_hold.run_id (Console_hold.series_label info) in
  match
    Console_hold.with_target backend ~kind:Console_claim.Claim_record.Run ~id
      ~busy:Console_hold.busy_exit on_console
  with
  | Ok code -> code
  | Error e ->
      print_endline ("[Console] " ^ e);
      1
