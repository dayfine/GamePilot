(** Visual stall detector for map-free overworld walks (such as Area Zero),
    judging how the ground left and right of the player sprite moves. When
    correlated optical flow stays near zero for {!stall_ms} while the player is
    trying to walk forward, the walk is snagged on a rock, fence or wall.
    GamePilot's own. *)

type t
(** Running stall window state. *)

(** Result of updating the stall watch on one frame. *)
type verdict =
  | Moving
      (** The ground moves, has not stood still for {!stall_ms} yet, or was not
          read on this frame: a stall goes on after a frame without a reading.
      *)
  | Stalled of int
      (** Milliseconds since the first frame on which it stood still, those
          without a reading in between counted too. *)

val stall_ms : int
(** 1000 ms of sustained near-zero ground flow counts as stalled. *)

val create : unit -> t
(** A fresh stall watch with no accumulated stall time. *)

type band = { speed_per_s : float; response : float }
(** One band's motion since the picture before: pictures a second, a move to the
    side a share of the picture's width and one up or down of its height; and
    how surely the two pictures were matched, 0 to 1. *)

type bands = { left : band option; right : band option }
(** The two bands' readings on one frame, [None] where there is none yet. *)

val unread : bands
(** No reading of either. *)

val text : bands -> string
(** Both, for a log line. *)

val judge : t -> t_ms:float -> bands -> t * verdict
(** Advance the stall watch with one frame's readings. New sticks start the
    probes anew: up to 0.6 s without a reading are {!Moving} themselves, but do
    not end a stall. *)
