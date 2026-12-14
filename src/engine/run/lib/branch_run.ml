module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) = struct
  module Plan = Engine_plan.Plan.Make (T) (Raw)
  module Game = Game.Make (T) (Raw)
  module Failure = Failure.Make (T)
  module Log_line = Log_line.Make (T)
  module Changes = Change_promises.Make (T) (Raw)

  let text words : Log_line.t = [ Text words ]
  let ignore_progress _ = ()

  let event_line (checkpoint : Plan.checkpoint) index (event : Plan.event) rest
      : Log_line.t =
    Text
      (Printf.sprintf "[Run] %s #%d %s: " checkpoint.checkpoint_id (index + 1)
         event.id)
    :: rest

  let log_end ~say notify line = function
    | Ok () ->
        say (line (text "done"));
        notify Event_progress.Passed
    | Error reason ->
        let reason : Log_line.t = [ Reason reason ] in
        say (line (Text "failed: " :: reason));
        notify (Event_progress.Failed reason)

  let choose (game : Game.t) (b : Plan.branch) =
    if game.flag_holds b.when_ then ("then", b.then_, b.else_)
    else ("else", b.else_, b.then_)

  let run_one ~say ~checkpoint ~index ~run_event (game : Game.t) progress
      (sub : Plan.event) =
    let sub_line = event_line checkpoint index sub in
    match List.find_opt game.flag_holds sub.skip_if with
    | Some flag ->
        say (sub_line (text ("skipped (" ^ flag ^ ")")));
        Ok (Changes.after sub progress `Skipped)
    | None ->
        let result = run_event ignore_progress sub_line sub progress in
        log_end ~say ignore_progress sub_line (Result.map ignore result);
        result

  let rec run_arm ~say ~checkpoint ~index ~run_event game progress = function
    | [] -> Ok progress
    | sub :: rest ->
        Result.bind
          (run_one ~say ~checkpoint ~index ~run_event game progress sub)
          (fun progress ->
            run_arm ~say ~checkpoint ~index ~run_event game progress rest)

  let run ~say ~notify ~line ~checkpoint ~index ~run_event ~check_declared game
      event (b : Plan.branch) progress =
    let arm_name, chosen, unchosen = choose game b in
    let msg =
      Printf.sprintf "branch %s -> %s (%d events)" b.when_ arm_name
        (List.length chosen)
    in
    say (line (text msg));
    notify Event_progress.Started;
    let progress =
      List.fold_left (fun p e -> Changes.after e p `Skipped) progress unchosen
    in
    let ran = run_arm ~say ~checkpoint ~index ~run_event game progress chosen in
    Result.bind ran (fun progress ->
        Result.map (fun () -> progress) (check_declared game event))
end
