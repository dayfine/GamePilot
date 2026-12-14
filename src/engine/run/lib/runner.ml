open Engine_postcondition

module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) = struct
  module Plan = Engine_plan.Plan.Make (T) (Raw)
  module Game = Game.Make (T) (Raw)
  module Failure = Failure.Make (T)
  module Log_line = Log_line.Make (T)
  module Changes = Change_promises.Make (T) (Raw)
  module Branch = Branch_run.Make (T) (Raw)
  module Save = End_save.Make (T) (Raw)
  module Start = Start_place.Make (T) (Raw)

  let failure_at (checkpoint : Plan.checkpoint) index (event : Plan.event)
      reason =
    {
      Failure.checkpoint_id = checkpoint.checkpoint_id;
      event_index = index;
      event_id = event.id;
      reason;
    }

  (* The name of the game action the event needs and the game lacks. *)
  let rec missing_action (game : Game.t) (event : Plan.event) =
    match (event.kind, event.way) with
    | Named_action _, Some name when not (List.mem_assoc name game.game_actions)
      ->
        Some name
    | Branch { then_; else_; _ }, _ ->
        List.find_map (missing_action game) (then_ @ else_)
    | _ -> None

  let missing_handler game (checkpoint : Plan.checkpoint) =
    let at i e =
      Option.map
        (fun n -> failure_at checkpoint i e (No_handler n))
        (missing_action game e)
    in
    List.find_map Fun.id (List.mapi at checkpoint.events)

  let dispatch (game : Game.t) (event : Plan.event) =
    match (event.kind, event.way) with
    | Game action, _ -> game.run_own event action
    | Named_action args, Some name ->
        (List.assoc name game.game_actions) event args
    | _ -> game.run_builtin event

  (* The event's declared_after against where the game reads the player. *)
  let check_declared (game : Game.t) (event : Plan.event) =
    match (event.declared_after, game.position ()) with
    | Some declared, Some observed
      when not (Game.pose_matches game declared observed) ->
        Error (Failure.Not_at_declared { declared; observed })
    | _ -> Ok ()

  let text words : Log_line.t = [ Text words ]

  let run_leaf ~say ~time_limit (game : Game.t) notify line (event : Plan.event)
      progress =
    say
      (line
         (text
            (if event.why = "" then "start" else "start (" ^ event.why ^ ")")));
    notify Event_progress.Started;
    match
      Event_time_limit.run time_limit ~event_s:event.time_limit_s (fun () ->
          dispatch game event)
    with
    (* A handler that raises is logged as failed; the exception passes on. *)
    | exception error ->
        let reason = text (Printexc.to_string error) in
        say (line (Text "failed: " :: reason));
        notify (Event_progress.Failed reason);
        raise error
    | Error cause -> Error (Failure.Handler cause)
    | Ok () ->
        Result.map
          (fun () -> Changes.after event progress `Ran)
          (check_declared game event)

  let rec run_event ~say ~time_limit (game : Game.t) checkpoint index notify
      line (event : Plan.event) progress =
    match event.kind with
    | Branch b ->
        Branch.run ~say ~notify ~line ~checkpoint ~index
          ~run_event:(run_event ~say ~time_limit game checkpoint index)
          ~check_declared game event b progress
    | _ -> run_leaf ~say ~time_limit game notify line event progress

  let step ~say ~on_event ~time_limit (game : Game.t)
      (checkpoint : Plan.checkpoint) index progress (event : Plan.event) =
    let notify = on_event index in
    let line = Branch.event_line checkpoint index event in
    match List.find_opt game.flag_holds event.skip_if with
    | Some flag ->
        say (line (text ("skipped (" ^ flag ^ ")")));
        notify (Event_progress.Skipped flag);
        Ok (Changes.after event progress `Skipped)
    | None ->
        let result =
          run_event ~say ~time_limit game checkpoint index notify line event
            progress
        in
        Branch.log_end ~say notify line (Result.map ignore result);
        Result.map_error (failure_at checkpoint index event) result

  (* The end check's verdict: [Ok] or the failure reason. *)
  let end_verdict (game : Game.t) declared =
    match game.position () with
    | Some observed when Game.pose_matches game declared observed -> Ok ()
    | observed -> Error (Failure.Not_at_end { declared; observed })

  (* After the last event: the player stands at [declared], and a game that
     cannot tell fails it. The C++ end check (map and tile) is in
     [Pokemon/AutoStory/Pokemon_StoryPostconditionCheck.cpp] on [frlg/lean]. *)
  let check_end ~say (game : Game.t) (checkpoint : Plan.checkpoint) index
      declared =
    let id = checkpoint.checkpoint_id in
    let verdict = end_verdict game declared in
    say
      (Log_line.Text ("[Run] " ^ id ^ " end ")
      :: Pose declared
      ::
      (match verdict with
      | Ok () -> [ Text ": holds" ]
      | Error reason -> [ Text ": failed: "; Reason reason ]));
    Result.map_error
      (fun reason ->
        {
          Failure.checkpoint_id = id;
          event_index = index;
          event_id = "end";
          reason;
        })
      verdict

  let unmet_failure (checkpoint : Plan.checkpoint) index unmet =
    {
      Failure.checkpoint_id = checkpoint.checkpoint_id;
      event_index = index;
      event_id = "postconditions";
      reason = Unmet_postconditions unmet;
    }

  (* After the end position: the plan's postconditions, read and checked; one
     failed or not read fails the run. A promise of a change that no event able
     to make it ran passes ({!Change_promises}). *)
  let check_postconditions ~say ~progress (checkpoint : Plan.checkpoint) index
      (promised, observe) =
    let results =
      List.map (Changes.settle progress)
        (T.Postconditions.check promised (observe promised))
    in
    List.iter
      (fun line -> say (text line))
      (Postcondition.log_lines ~tag:"Postcondition" checkpoint.checkpoint_id
         results);
    match Postcondition.unmet results with
    | [] -> Ok ()
    | unmet -> Error (unmet_failure checkpoint index unmet)

  let check_end_position ~say game checkpoint index = function
    | None -> Ok ()
    | Some declared -> check_end ~say game checkpoint index declared

  let check_end_state ~say ~progress checkpoint index = function
    | Some checks -> check_postconditions ~say ~progress checkpoint index checks
    | None -> Ok ()

  let finish ~say ~progress (game : Game.t) checkpoint index ~end_at ~end_state
      =
    let checked =
      Result.bind (check_end_position ~say game checkpoint index end_at)
        (fun () -> check_end_state ~say ~progress checkpoint index end_state)
    in
    if Result.is_ok checked then
      say (text ("[Run] " ^ checkpoint.Plan.checkpoint_id ^ ": done"));
    checked

  (* A partial run that stops before the last event checks no end: the player
     is not there. *)
  let finish_partial ~say checkpoint index =
    say
      (text
         (Printf.sprintf
            "[Run] %s: stopped after #%d (--to-event): end not checked"
            checkpoint.Plan.checkpoint_id index));
    Ok ()

  let finish_run ~say ~progress game checkpoint index = function
    | Some (end_at, end_state) ->
        finish ~say ~progress game checkpoint index ~end_at ~end_state
    | None -> finish_partial ~say checkpoint index

  (* [step] runs one event: {!step} with the run's [say], [on_event] and
     [time_limit]. *)
  let rec run_from ~say ~step ?(progress = Changes.nothing_yet) (game : Game.t)
      checkpoint ~ends index = function
    | [] -> finish_run ~say ~progress game checkpoint index ends
    | (i, event) :: rest -> (
        match step game checkpoint i progress event with
        | Error _ as failed -> failed
        | Ok progress ->
            run_from ~say ~step ~progress game checkpoint ~ends (i + 1) rest)

  let event_ids (checkpoint : Plan.checkpoint) =
    List.map (fun (e : Plan.event) -> e.id) checkpoint.events

  let start_line (checkpoint : Plan.checkpoint) = function
    | None ->
        Printf.sprintf "[Run] %s: start, %d events" checkpoint.checkpoint_id
          (List.length checkpoint.events)
    | Some range ->
        let first, last = Event_range.describe range (event_ids checkpoint) in
        Printf.sprintf "[Run] %s: start at %s, to %s, of %d events"
          checkpoint.checkpoint_id first last
          (List.length checkpoint.events)

  let not_started id failure : Log_line.t =
    [ Text ("[Run] " ^ id ^ ": not started: "); Failure failure ]

  (* Before event 1: end_place promises all pass already (not change promises). *)
  let already_at_end ~end_state (range : Event_range.t) =
    match (range.first, end_state) with
    | 0, Some (promised, observe) ->
        Option.bind (T.end_place promised) (fun place ->
            let results = T.Postconditions.check place (observe place) in
            if results <> [] && Postcondition.unmet results = [] then Some place
            else None)
    | _ -> None

  (* At its end already: every event is reported skipped, none runs, and the
     checkpoint passes. *)
  let pass_at_end ~say ~on_event (checkpoint : Plan.checkpoint) place =
    let place = String.concat ", " (T.Postconditions.to_lines place) in
    List.iteri
      (fun i _ -> on_event i (Event_progress.Skipped "at its end"))
      checkpoint.events;
    say
      (text
         (Printf.sprintf
            "[Run] %s: already at its end (%s): passed, no event run"
            checkpoint.checkpoint_id place));
    Ok ()

  let run_range ?end_at ?end_state ~on_event ~time_limit ~require_start ~say
      game checkpoint range =
    let selected = Event_range.select range checkpoint.Plan.events in
    let start_ok =
      if range.first = 0 && selected <> [] then
        Start.ensure ~require_known:require_start ~say game checkpoint
      else Ok ()
    in
    Result.bind start_ok (fun () ->
        let ends =
          if Event_range.reaches_end range checkpoint.Plan.events then
            Some (end_at, end_state)
          else None
        in
        run_from ~say
          ~step:(step ~say ~on_event ~time_limit)
          game checkpoint ~ends range.first selected)

  (* The whole checkpoint, from its first event to its last. *)
  let whole (range : Event_range.t) (checkpoint : Plan.checkpoint) =
    range.first = 0 && Event_range.reaches_end range checkpoint.events

  (* Only a whole run that passed (its end checks too, or already at its end)
     saves; a failed save fails the run. *)
  let run_started ?end_at ?end_state ~on_event ~time_limit ~save_end
      ~require_start ~say game checkpoint range =
    let passed =
      match already_at_end ~end_state range with
      | Some place -> pass_at_end ~say ~on_event checkpoint place
      | None ->
          run_range ?end_at ?end_state ~on_event ~time_limit ~require_start ~say
            game checkpoint range
    in
    if save_end && whole range checkpoint then
      Result.bind passed (fun () -> Save.run ~say game checkpoint)
    else passed

  let run ?end_at ?end_state ?(on_event = fun _ _ -> ()) ?events
      ?(save_end = false) ?(require_start = false) ~time_limit ~say
      (game : Game.t) (checkpoint : Plan.checkpoint) =
    let id = checkpoint.checkpoint_id in
    match missing_handler game checkpoint with
    | Some failure ->
        say (not_started id failure);
        Error failure
    | None ->
        say (text (start_line checkpoint events));
        let range =
          Option.value events ~default:{ Event_range.first = 0; last = None }
        in
        run_started ?end_at ?end_state ~on_event ~time_limit ~save_end
          ~require_start ~say game checkpoint range
end
