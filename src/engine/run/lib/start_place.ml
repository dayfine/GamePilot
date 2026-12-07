module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) = struct
  module Plan = Engine_plan.Plan.Make (T) (Raw)
  module Game = Game.Make (T) (Raw)
  module Failure = Failure.Make (T)
  module Log_line = Log_line.Make (T)

  let failure (checkpoint : Plan.checkpoint) reason =
    {
      Failure.checkpoint_id = checkpoint.checkpoint_id;
      event_index = 0;
      event_id = "start";
      reason;
    }

  let log_start ~say id declared tail =
    say (Log_line.Text ("[Run] " ^ id ^ " start ") :: Pose declared :: tail)

  let fail ~say (checkpoint : Plan.checkpoint) declared reason =
    log_start ~say checkpoint.checkpoint_id declared
      [ Text ": failed: "; Reason reason ];
    Error (failure checkpoint reason)

  let verify_after_move ~say (game : Game.t) (checkpoint : Plan.checkpoint)
      declared =
    match game.position () with
    | Some observed when Game.pose_matches game declared observed ->
        log_start ~say checkpoint.checkpoint_id declared [ Text ": holds" ];
        Ok ()
    | observed ->
        fail ~say checkpoint declared (Not_at_start { declared; observed })

  let move_then_verify ~say (game : Game.t) (checkpoint : Plan.checkpoint)
      declared move =
    log_start ~say checkpoint.checkpoint_id declared
      [ Text ": moving to start" ];
    match move declared with
    | Error cause -> fail ~say checkpoint declared (Handler cause)
    | Ok () -> verify_after_move ~say game checkpoint declared

  let when_elsewhere ~say (game : Game.t) (checkpoint : Plan.checkpoint)
      declared observed =
    match game.move_to_start with
    | Some move -> move_then_verify ~say game checkpoint declared move
    | None ->
        fail ~say checkpoint declared
          (Not_at_start { declared; observed = Some observed })

  let check_declared ~require_known ~say (game : Game.t)
      (checkpoint : Plan.checkpoint) declared =
    match game.position () with
    | Some observed when Game.pose_matches game declared observed ->
        log_start ~say checkpoint.checkpoint_id declared [ Text ": holds" ];
        Ok ()
    | None when not require_known -> Ok ()
    | None ->
        fail ~say checkpoint declared
          (Not_at_start { declared; observed = None })
    | Some observed -> when_elsewhere ~say game checkpoint declared observed

  let ensure ?(require_known = false) ~say (game : Game.t)
      (checkpoint : Plan.checkpoint) =
    match checkpoint.start with
    | None -> Ok ()
    | Some declared ->
        check_declared ~require_known ~say game checkpoint declared
end
