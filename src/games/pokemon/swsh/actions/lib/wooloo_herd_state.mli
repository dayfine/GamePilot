(** Sword and Shield, Turffield's Gym mission: where a herd stands
    ({!Wooloo_herd}), between its steps. New code, no fork counterpart. *)

type t = {
  step : int;  (** Steps taken. *)
  pushes : int;  (** Steps that pushed. *)
  sweeps : int;  (** Sweeps started. *)
  cleared : int;  (** Screens cleared. *)
  progress : Wooloo_progress.t;  (** Progress, sightings and the blacklist. *)
  walker : Wooloo_sweep.t;  (** The sweep under way. *)
  previous : Swsh_readers.Wooloo_flock.blob list;
      (** The wool of the last look, for tracking. *)
  quiet_goals : int option;
      (** The goals left when chasing stopped for want of progress. *)
  timing : Wooloo_timing.t;  (** Goal and lane times. *)
  pen_end : Wooloo_pen_end.t;  (** What the bales showed. *)
  search : Wooloo_search.t;  (** The count board and the search. *)
  sweep_started_ms : float;  (** When the sweep started. *)
  sweep_wool : int;  (** Wool in the pen when the sweep started. *)
  last_wool : int;  (** Wool in the pen at the last look. *)
  started_ms : float;  (** When the herd started. *)
}
(** A herd between steps. *)

val start : Swsh_rules.herd -> now:float -> t
(** Before the first look: no sweep yet, the player at {!Wooloo_sweep.origin}.
*)

val chased :
  t -> Swsh_readers.Wooloo_flock.blob -> Wooloo_push.move -> moved_ms:float -> t
(** After a chase move toward the target that moved the player [moved_ms]: the
    position, the bales' look north, progress and the pushes. *)
