(** The checkpoint engine over one game family: its plans (read and printed),
    its handlers, the runner, and what a run keeps and loops. A family applies
    it once (Pokémon: [Pokemon_engine]) for its games to use
    ([docs/design/Engine-Boundary.md], section 2).

    The family gives its rules [T] and two formats, each for one edge: [C] for
    {!Make.Plan_decode}, [S] for {!Make.Event_snapshot}. [T] comes first and
    alone so every module is applied to the same path [T], and the plan's types
    are the same for the decoder, the text and the runner. *)

(** The engine's modules over [T]. *)
module Make
    (T : Engine_rules.GAME_RULES)
    (C : Engine_plan_format.Plan_format.PLAN_FORMAT with module T = T)
    (S : Engine_event_snapshot.Event_snapshot.SNAPSHOT) : sig
  (** {!Engine_plan.Plan.Make}: the plan's types, a game action's args the
      plan's JSON ({!Engine_plan_format.Raw_json}). *)
  module Plan : module type of struct
    include Engine_plan.Plan.Make (T) (Engine_plan_format.Raw_json)
  end

  (** {!Engine_plan_format.Plan_decode.Make}: reads a plan file. *)
  module Plan_decode : module type of struct
    include Engine_plan_format.Plan_decode.Make (T) (C)
  end

  (** {!Engine_text.Plan_text.Make}: a plan as text. *)
  module Plan_text : module type of struct
    include Engine_text.Plan_text.Make (T)
  end

  (** {!Engine_run.Failure.Make}: why a run stopped, and
      {!Engine_text.Failure_text.Make}: that as text. *)
  module Failure : sig
    include module type of struct
      include Engine_run.Failure.Make (T)
    end

    include module type of struct
      include Engine_text.Failure_text.Make (T)
    end
  end

  (** {!Engine_run.Game.Make}: the game's handlers. *)
  module Game : module type of struct
    include Engine_run.Game.Make (T) (Engine_plan_format.Raw_json)
  end

  (** {!Engine_run.Runner.Make}, its lines printed to the game's log. *)
  module Runner : sig
    val run :
      ?end_at:T.Pose.t ->
      ?end_state:
        T.Postconditions.t * (T.Postconditions.t -> T.Postconditions.reads) ->
      ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
      ?events:Engine_run.Event_range.t ->
      ?save_end:bool ->
      ?require_start:bool ->
      ?time_limit:Engine_run.Event_time_limit.t ->
      Game.t ->
      Plan.checkpoint ->
      (unit, Failure.t) result
    (** {!Engine_run.Runner.Make.run}, its lines printed to [game.log] and a
        failed event's reason given to [on_event]. Each event runs under its
        time limit ({!Engine_run.Event_time_limit}) on the daemon clock, unless
        [time_limit] (a test's fake clock) says otherwise. *)
  end

  (** {!Engine_watch.Plan_watch.Make}: a plan's run on the watch page, its
      events as the steps. *)
  module Plan_watch : module type of struct
    include Engine_watch.Plan_watch.Make (T) (Engine_plan_format.Raw_json)
  end

  (** {!Engine_event_snapshot.Event_snapshot}: where a run keeps its states, and
      what it keeps beside them through [S]. *)
  module Event_snapshot : sig
    include module type of struct
      include Engine_event_snapshot.Event_snapshot
    end

    include module type of struct
      include Engine_event_snapshot.Event_snapshot.Make (S)
    end
  end

  (** {!Engine_run.Repeat_until.Make}: a looped checkpoint, its lines printed to
      the game's log. *)
  module Repeat_until : sig
    include module type of struct
      include Engine_run.Repeat_until.Make (T) (Engine_plan_format.Raw_json)
    end

    val run :
      ?time_limit:Engine_run.Event_time_limit.t ->
      limits ->
      goal:(unit -> (bool, Failure.cause) result) ->
      Game.t ->
      Plan.checkpoint ->
      (int, stop) result
    (** {!Engine_run.Repeat_until.Make.run}, printed to [game.log], each event
        under its time limit as in {!Runner.run}. *)

    val stop_to_string : stop -> string
    (** {!Engine_text.Run_text.Make.stop}. *)
  end
end
