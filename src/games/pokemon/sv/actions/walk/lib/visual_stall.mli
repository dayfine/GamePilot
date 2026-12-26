(** Visual stall detector for map-free overworld walks (such as Area Zero),
    reading two lower-ground [core.motion_flow@1] probes left and right of the
    player sprite. When correlated optical flow stays near zero for {!stall_ms}
    while the player is trying to walk forward, the walk is snagged on a rock,
    fence or wall. GamePilot's own. *)

type t
(** Running stall window state. *)

(** Result of updating the stall watch on one frame. *)
type verdict =
  | Moving  (** Visual ground flow present, or below the stall window. *)
  | Stalled of int  (** Consecutive milliseconds with near-zero ground flow. *)

val stall_ms : int
(** 1000 ms of sustained near-zero ground flow counts as stalled. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Left and right lower-ground [core.motion_flow@1] probes. *)

val create : unit -> t
(** A fresh stall watch with no accumulated stall time. *)

type band = { speed_per_s : float; response : float }
(** One band's motion since the picture before: picture widths a second, and how
    surely the two pictures were matched, 0 to 1. *)

type bands = { left : band option; right : band option }
(** The two bands' readings on one frame, [None] where there is none yet. *)

val unread : bands
(** No reading of either. *)

val bands : Effects.measurements -> bands
(** The frame's readings. *)

val text : bands -> string
(** Both, for a log line. *)

val judge : t -> t_ms:float -> bands -> t * verdict
(** Advance the stall watch with one frame's readings. New sticks start the
    probes anew: a moment without a reading says nothing, neither way. *)

val update : t -> t_ms:float -> Effects.measurements -> t * verdict
(** {!judge} on the frame's {!bands}. *)
