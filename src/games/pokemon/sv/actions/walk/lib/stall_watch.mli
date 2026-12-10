(** Stall detection for one map waypoint: holds that add up to {!stall_ms} while
    the player never gets {!min_gain_px} closer to the pin than its best read
    mean the walk is pressed on something (a wall or ledge) rather than slow.
    Checked after every hold of the waypoint, sidesteps and wild-battle restarts
    included. *)

type t
(** One waypoint's best distance so far, the hold time since it, and the point
    its walk last restarted from. *)

val stall_ms : int
(** Hold time without a new best that counts as stalled: at ride speed (13.3
    px/s) about 80 px of travel that never came. *)

val min_gain_px : float
(** How much closer a read must be to count as a new best. *)

val create : unit -> t
(** A fresh watch, for a new waypoint. *)

(** What one more read says. *)
type verdict =
  | Moving  (** a new best, or not stalled long enough yet *)
  | Stalled of { held_ms : int; best_px : float }
      (** [held_ms] of holds since the best read, [best_px] from the pin *)

val note : t -> distance_px:float -> hold_ms:int -> verdict
(** [note t ~distance_px ~hold_ms]: after a hold of [hold_ms] the pin read
    [distance_px] from the waypoint. A new best resets the count. *)

val check :
  t ->
  name:string ->
  Stick_walk.Map_leg.waypoint ->
  hold_ms:int ->
  Stick_walk.Map_leg.point ->
  (unit, Engine_run.Failure.cause) result
(** {!note} with the read [p]'s distance to the waypoint; a stall fails as
    [leg_stalled], naming the walk [name], the waypoint and where it stuck. *)

val restart :
  t -> pin:Stick_walk.Map_leg.point -> Stick_walk.Map_leg.point -> bool
(** [restart t ~pin p]: the waypoint's walk starts again from the read [p], with
    a fresh count; [true] when [p] is not {!min_gain_px} closer to [pin] than
    the last restart point, so the holds since moved the player nowhere. *)
