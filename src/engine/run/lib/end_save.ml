let save_failed_code = "save_failed"

module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) = struct
  module Plan = Engine_plan.Plan.Make (T) (Raw)
  module Game = Game.Make (T) (Raw)
  module Failure = Failure.Make (T)
  module Log_line = Log_line.Make (T)

  let failure (checkpoint : Plan.checkpoint) (cause : Failure.cause) =
    let detail =
      if cause.code = save_failed_code then cause.detail
      else Failure.cause_to_string cause
    in
    {
      Failure.checkpoint_id = checkpoint.checkpoint_id;
      event_index = List.length checkpoint.events;
      event_id = "save";
      reason =
        Handler { code = save_failed_code; detail; repeats = cause.repeats };
    }

  let run ~say (game : Game.t) (checkpoint : Plan.checkpoint) =
    let id = checkpoint.checkpoint_id in
    say ([ Text ("[Run] " ^ id ^ ": saving its end") ] : Log_line.t);
    match game.save () with
    | Ok () ->
        say [ Text ("[Run] " ^ id ^ ": end saved") ];
        Ok ()
    | Error cause ->
        let failure = failure checkpoint cause in
        say
          [ Text ("[Run] " ^ id ^ ": end not saved: "); Reason failure.reason ];
        Error failure
end
