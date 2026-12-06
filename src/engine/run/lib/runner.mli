(** Runs a checkpoint's events in order through a game's handlers
    ({!Game.Make.t}).

    Before any event runs, every game action the checkpoint names must have a
    handler. Then, as {!Repeat_until} runs no round once its goal holds, a
    checkpoint already at its end runs no event: when the promises of
    [end_state] name where it ends ({!Engine_rules.GAME_RULES.end_place}) and
    every one of those passes before the first event, each event is reported
    skipped,
    ["[Run] <checkpoint>: already at its end (<place>): passed, no event run"]
    is logged, and the checkpoint passes. Nothing else is read then: no end
    position, and no promise of a change from the start. A run that starts past
    the first event does not check it. Otherwise, per event: it is skipped when
    a flag its [skip_if] names holds; otherwise its handler runs, and once it
    passes, the game's position (when it can tell) must match its
    [declared_after] ({!Engine_rules.POSE.matches}). The first event that fails
    stops the run. Each event's start (with its [why]), skip, end and failure is
    logged as ["[Run] <checkpoint> #<n> <event>: ..."]. A handler that raises is
    logged as failed and the exception passes through.

    The runner prints none of the game's rules: it says each line as a
    {!Log_line.Make.t}, poses and failures kept as values, and the engine prints
    it through the game's text ([Program_engine.Make]'s [Runner], which keeps
    this module's lines as they read).

    An event's [once_per_save] is the game's to honour in its handler: only the
    game knows what its save already holds. The runner never reloads (the
    caller, or {!Repeat_until}, decides that), and saves only a passing end when
    asked ([save_end]).

    The end save is not in the fork's runner ({!End_save}). *)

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
  (** With [end_at] (the checkpoint's declared end), after the last event the
      player must read there, or the run fails with {!Failure.Make.Not_at_end}
      (also when the game cannot tell where they are), logged as
      ["[Run] <checkpoint> end <pose>: holds"] or [": failed: ..."]. The C++ end
      check, of the map and tile, is in
      [Pokemon/AutoStory/Pokemon_StoryPostconditionCheck.cpp] on the fork's
      [frlg/lean].

      With [end_state] (the plan's promises and the game's reader of them), once
      the end position holds the game reads what the plan promises and every one
      must pass ({!Engine_rules.POSTCONDITIONS.check}); one failed or not read
      fails the run with {!Failure.Make.Unmet_postconditions}. Each is logged as
      ["[Postcondition] <checkpoint> <what>: <verdict>: <detail>"] with a
      summary line. When every event the run took was skipped, a promise of a
      change from the start (a count gained or used, money spent) passes
      ({!Engine_postcondition.Postcondition.after_every_event_skipped}): the
      flags that skipped them say the save already holds what they do. Without
      [end_state] (a plan that states no postconditions, or none the game checks
      at the end) nothing is read.

      [on_event index progress] hears each event (index from 0) start, pass,
      fail (with the reason as logged) or be skipped, next to its log line (the
      watch page's plan). [say] hears every line the run logs.

      With [events], only those events run ({!Event_range}), numbered as in the
      whole checkpoint; the start is logged as
      ["[Run] <checkpoint>: start at #13 <event>, to #14 <event>, of 14 events"].
      A range that stops before the last event checks neither [end_at] nor
      [end_state] (logged as
      ["... stopped after #<n> (--to-event): end not checked"]).

      With [save_end] ([false] by default), once a run over the whole checkpoint
      (not a range from a later event or to an earlier one) has passed, its end
      checks included, or passed already at its end, the game saves
      ({!End_save.Make.run}). A save that fails fails the run. A run that failed
      saves nothing.

      An event that runs past its limit (its plan's [time_limit_s], else
      {!Event_time_limit.default_s}) is cut short by [time_limit] and fails with
      {!Event_time_limit.code}. *)
end
