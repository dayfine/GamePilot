(** Visual stall detector for map-free overworld walks (such as Area Zero),
    judging how the ground left and right of the player sprite moves. When
    correlated optical flow stays near zero for {!stall_ms} while the player is
    trying to walk forward, the walk is snagged on a rock, fence or wall. One
    side locked for {!one_band_ms} is enough: friends walk through the other.
    GamePilot's own. *)

type t
(** Running stall window state. *)

(** Result of updating the stall watch on one frame. *)
type verdict =
  | Moving
      (** The ground moves, has not stood still for long enough yet, or this
          frame does not tell: it was not read, or the camera turns. A stall
          goes on after such a frame. *)
  | Stalled of int
      (** Milliseconds since the first of the frames that tell of the stall, all
          those in between counted too. *)

val stall_ms : int
(** 1000 ms of sustained near-zero ground flow counts as stalled. So do frames
    with both bands locked, each within a second of the one before, whatever
    those in between read: a camera that swings to and fro over a pinned player.
*)

val one_band_ms : int
(** 2000 ms of one band locked, whatever the other reads, counts as stalled too:
    it is stiller and more surely matched than {!stall_ms} asks of the two. Up
    to a second without a locked reading does not end it; motion does, read
    while the camera is still. *)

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

val count_anew : t -> t
(** The same watch, its frames with both bands locked forgotten: the sticks go
    another way, or the player is not running, and they say nothing of now. *)

val only_locked : t -> t
(** The same watch with nothing but its frames with both bands locked: in a
    dodge the ground beside a running player can look still, but not locked on
    both sides. *)

val judge : t -> t_ms:float -> camera_turns:bool -> bands -> t * verdict
(** Advance the stall watch with one frame's readings. With both bands locked
    the camera is taken to be still. A turning camera, and up to 0.6 s without a
    reading, as after new sticks, are {!Moving} themselves but do not end a
    stall, unless more than a second passes without a reading by a still camera.
*)
