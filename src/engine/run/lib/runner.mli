(** Runs a checkpoint's events in order through a game's handlers
    ({!Game.Make.t}), once every game action it names has a handler.

    An event is skipped when a flag its [skip_if] names holds; else its handler
    runs and the game's position must then match its [declared_after]. The first
    failure stops the run; a checkpoint already at its end runs no event. The
    game honours [once_per_save]; the runner never reloads, and says its lines
    as values for the game's text to print. *)

open Engine_plan

(** The runner over the game's rules. *)
module Make (T : Engine_rules.GAME_RULES) (Raw : Plan.RAW) : sig
  val run :
    ?end_at:T.Pose.t ->
    ?end_state:
      T.Postconditions.t * (T.Postconditions.t -> T.Postconditions.reads) ->
    ?on_event:(int -> Log_line.Make(T).t Event_progress.t -> unit) ->
    ?events:Event_range.t ->
    ?save_end:bool ->
    time_limit:Event_time_limit.t ->
    say:(Log_line.Make(T).t -> unit) ->
    Game.Make(T)(Raw).t ->
    Plan.Make(T)(Raw).checkpoint ->
    (unit, Failure.Make(T).t) result
  (** Runs the checkpoint, or its [events] range; after the last event the
      player must be at [end_at] and the [end_state] promises must pass. With
      [save_end], a passing whole run saves its end ({!End_save}, not in the
      fork). [on_event] hears each event's progress, [say] every line. *)
end
