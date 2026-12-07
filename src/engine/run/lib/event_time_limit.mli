(** How long one event may run before it fails, and how the run stops it: the
    runner's watchdog against an event that never ends (a walk that never
    arrives, a battle that waits for a screen no reader knows).

    Every event has a limit, its plan's [time_limit_s] else {!default_s}; past
    it the event fails with the cause {!code}, retried like any failure. The
    engine has no clock: the program engine gives {!t.within}, which cuts the
    handler short at its next wait on the game. *)

type t = {
  within : 'a. limit_ms:int -> (unit -> 'a) -> 'a option;
      (** [within ~limit_ms f]: [Some] what [f] returned, or [None] when it was
          cut short past [limit_ms]. *)
}
(** The means to cut a handler short. *)

val default_s : int
(** 420 s (7 min): the limit of an event whose plan sets none. *)

val code : string
(** ["event_time_limit"]: the failure cause of an event past its limit. *)

val run :
  t ->
  event_s:int option ->
  (unit -> (unit, Failure.cause) result) ->
  (unit, Failure.cause) result
(** Runs the handler under the event's limit: its own ([event_s]), else
    {!default_s}. Past it, an [Error] with {!code} and
    ["ran past its <n> s limit"]. *)
