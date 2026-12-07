(** Sword and Shield, Turffield's Gym mission: which Wooloo to herd next and the
    one stick move that brings the player to its south side or pushes it north,
    from where the blobs of {!Swsh_readers.Wooloo_flock} and the player stand on
    one frame. Screen up is north, toward the mat; the camera follows the
    player, so a frame's positions are relative to the player. Ported from the
    hand prototype that herded the first pen on the console; new code, no fork
    counterpart. *)

type point = { x : float; y : float }
(** A spot on a 1920x1080 frame, [y] down the screen. *)

val usual_player : point
(** Where the camera keeps the player's shirt, for a frame whose reader did not
    find it. *)

val targets :
  avoid:(Swsh_readers.Wooloo_flock.blob -> bool) ->
  Swsh_readers.Wooloo_flock.blob list ->
  Swsh_readers.Wooloo_flock.blob list
(** The blobs worth herding: wool, not cut at a frame edge (its centre is not
    where the sheep is), and not one [avoid] names. *)

val nearest :
  player:point ->
  Swsh_readers.Wooloo_flock.blob list ->
  Swsh_readers.Wooloo_flock.blob option
(** The blob whose centre is nearest the player, or [None] for none. *)

(** What a move is for. *)
type kind =
  | Sidestep
      (** The player is level with or north of the target, in its column: step
          sideways out of its way. *)
  | Down  (** Walk south until the player is below the target. *)
  | Align  (** Walk sideways into the target's column. *)
  | Push  (** Below and in line: run north into it. *)

val kind_name : kind -> string
(** ["sidestep"], ["down"], ["align"] or ["push"]. *)

type move = {
  kind : kind;
  heading_deg : float;  (** Stick heading, clockwise from screen up. *)
  hold_ms : int;  (** How long the stick is held. *)
  settle_ms : int;  (** How long to wait after it, for the flock to settle. *)
}
(** One stick hold. *)

val clearance_px : float
(** How far beyond its radius the player stands below a target before pushing,
    and how far to the side it must be to walk past it. *)

val hold_for : float -> int
(** The hold that covers this many pixels: 2.5 ms a pixel, kept to 250..1200 ms.
*)

val describe : move -> Swsh_readers.Wooloo_flock.blob -> string
(** A move toward a target for the log:
    ["push (980, 300) r 40: 0 deg 1200 ms, settle 1200 ms"]. *)

val move_toward : player:point -> Swsh_readers.Wooloo_flock.blob -> move
(** The next move for this target. In order: in its column (within its radius
    and {!clearance_px} sideways) and not below it, a 500 ms {!Sidestep} away
    from it (right when dead centre); short of {!clearance_px} below its edge,
    {!Down} by {!hold_for} the gap; more than 45 px off its column, {!Align} by
    {!hold_for} the offset; otherwise {!Push} north for 1200 ms and settle 1200
    ms. Other moves settle 150 ms. *)

val ms_per_px : float
(** Stick ms per frame pixel of distance, as {!hold_for} counts it. *)

val move_aside :
  player:point -> toward_west:bool -> Swsh_readers.Wooloo_flock.blob -> move
(** The next move to push a Wooloo sideways, west or east, as {!move_toward}
    pushes north: from its row, the player gets to its far side ({!clearance_px}
    beyond its edge; out of its row first, south, if on the near side), lines up
    with its row, then a 500 ms {!Push} toward the side with a 500 ms settle. *)

val ahead : player:point -> Swsh_readers.Wooloo_flock.blob -> bool
(** Whether a blob is north of the player and within {!clearance_px} of its
    column: a walk north pushes it. *)
