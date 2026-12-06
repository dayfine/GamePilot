(** Sword and Shield, Turffield's Gym mission: how long each of a sweep's goals
    and lanes took, for the herd's log ({!Wooloo_sweep}). New code, no fork
    counterpart. *)

type goal_mark = {
  number : int;  (** The sweep's number. *)
  left : int;  (** Goals left in the sweep, this one included. *)
  name : string;  (** The goal's name for the log. *)
  started_ms : float;  (** When the herd first stepped toward it. *)
}
(** The goal under way. *)

type t = {
  lane : Wooloo_sweep.lane_mark option;  (** The lane under way. *)
  goal : goal_mark option;  (** The goal under way. *)
}
(** The goal and lane under way. *)

val start : t
(** No goal or lane yet. *)

val follow : t -> Wooloo_sweep.t -> now:float -> wool:int -> t * string list
(** Follow the sweep at a step (or, with no goals, at its end) with [wool] in
    the pen: a line for each goal or lane that ended since, such as
    ["SwSh herd sweep 1, lane 2 far wall: 8.5 s."]. *)
