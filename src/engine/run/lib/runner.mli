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
    ?require_start:bool ->
    time_limit:Event_time_limit.t ->
    say:(Log_line.Make(T).t -> unit) ->
    Game.Make(T)(Raw).t ->
    Plan.Make(T)(Raw).checkpoint ->
    (unit, Failure.Make(T).t) result
  (** Runs the checkpoint, or its [events] range. Before the first event, checks
      [checkpoint.start] and moves there if needed ({!Start_place});
      [require_start] also rejects an unknown position. After the last event,
      checks [end_at] and [end_state], and saves with [save_end] ({!End_save}).
  *)
end
