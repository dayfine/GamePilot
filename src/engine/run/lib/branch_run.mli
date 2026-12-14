(** Running a {!Engine_plan.Plan.Make.branch} event's chosen arm, plus shared
    event-line formatting and outcome logging for {!Runner}. *)

module Make (T : Engine_rules.GAME_RULES) (Raw : Engine_plan.Plan.RAW) : sig
  module Plan : module type of Engine_plan.Plan.Make (T) (Raw)
  module Game : module type of Game.Make (T) (Raw)
  module Failure : module type of Failure.Make (T)
  module Log_line : module type of Log_line.Make (T)
  module Changes : module type of Change_promises.Make (T) (Raw)

  val event_line :
    Plan.checkpoint -> int -> Plan.event -> Log_line.t -> Log_line.t
  (** Prefixes a log line with [[Run] <checkpoint> #<n> <event>: ]. *)

  val log_end :
    say:(Log_line.t -> unit) ->
    (Log_line.t Event_progress.t -> unit) ->
    (Log_line.t -> Log_line.t) ->
    (unit, Failure.reason) result ->
    unit
  (** Logs and notifies an event's pass/fail outcome. *)

  val run :
    say:(Log_line.t -> unit) ->
    notify:(Log_line.t Event_progress.t -> unit) ->
    line:(Log_line.t -> Log_line.t) ->
    checkpoint:Plan.checkpoint ->
    index:int ->
    run_event:
      ((Log_line.t Event_progress.t -> unit) ->
      (Log_line.t -> Log_line.t) ->
      Plan.event ->
      Changes.progress ->
      (Changes.progress, Failure.reason) result) ->
    check_declared:(Game.t -> Plan.event -> (unit, Failure.reason) result) ->
    Game.t ->
    Plan.event ->
    Plan.branch ->
    Changes.progress ->
    (Changes.progress, Failure.reason) result
  (** Chooses and runs [branch]'s active arm, marking the unchosen arm skipped
      in [Changes.progress]. *)
end
