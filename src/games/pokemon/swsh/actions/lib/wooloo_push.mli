(** Sword and Shield, Turffield's Gym mission: which Wooloo to herd next and the
    one stick move that brings the player to its south side or pushes it north,
    from where the blobs of {!Swsh_readers.Wooloo_flock} and the player stand on
    one frame. Screen up is north, toward the mat; the camera follows the
    player, so a frame's positions are relative to the player. New code, no fork
    counterpart. *)

type point = Screen_push.Screen_point.t = { x : float; y : float }
(** A spot on a 1920x1080 frame, [y] down the screen. *)

val usual_player : point
(** Where the camera keeps the player's shirt, for a frame whose reader did not
    find it. *)

val targets :
  avoid:(Swsh_readers.Wooloo_flock.blob -> bool) ->
  Swsh_readers.Wooloo_flock.blob list ->
  Swsh_readers.Wooloo_flock.blob list
(** The blobs worth herding: wool, not cut at a frame edge (its centre is not
    where the sheep is) unless it is a flock cut at the bottom edge only (wool
    south of the player, wider than two Wooloo), and not one [avoid] names. *)

val nearest :
  player:point ->
  Swsh_readers.Wooloo_flock.blob list ->
  Swsh_readers.Wooloo_flock.blob option
(** The blob whose centre is nearest the player, or [None] for none. *)

(** What a move is for ({!Screen_push.Push_plan.kind}). *)
type kind = Screen_push.Push_plan.kind =
  | Approach
  | Sidestep
  | Behind
  | Align
  | Push

val kind_name : kind -> string
(** ["approach"], ["sidestep"], ["behind"], ["align"] or ["push"]. *)

type move = Screen_push.Push_plan.move = {
  kind : kind;
  heading_deg : float;
  hold_ms : int;
  settle_ms : int;
}
(** One stick hold. *)

val clearance_px : float
(** How far beyond its radius the player stands below a target before pushing,
    and how far to the side it must be to walk past it. *)

val hold_for : float -> int
(** The hold that covers this many pixels: 2.5 ms a pixel, kept to 250..1200 ms.
*)

val distance : player:point -> Swsh_readers.Wooloo_flock.blob -> float
(** From the player to a blob's centre, in frame pixels. *)

val describe : move -> Swsh_readers.Wooloo_flock.blob -> string
(** A move toward a target for the log:
    ["push (980, 300) r 40: 0 deg 1200 ms, settle 1200 ms"]. *)

val move_toward : player:point -> Swsh_readers.Wooloo_flock.blob -> move
(** The next move to push this Wooloo north ({!Screen_push.Push_plan.next}). *)

val ms_per_px : float
(** Stick ms per frame pixel of distance, as {!hold_for} counts it. *)

val move_aside :
  player:point -> toward_west:bool -> Swsh_readers.Wooloo_flock.blob -> move
(** The next move to push a Wooloo west or east: from its far side, stepping
    south out of its row first. *)

val ahead : player:point -> Swsh_readers.Wooloo_flock.blob -> bool
(** Whether a blob is north of the player, within {!clearance_px} of its column
    and 250 px of it: a walk north pushes it. Further away, the herd closes in
    on it instead. *)
