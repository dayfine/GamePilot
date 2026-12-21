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
(** 2000 ms of sustained near-zero ground flow counts as stalled. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Left and right lower-ground [core.motion_flow@1] probes. *)

val create : unit -> t
(** A fresh stall watch with no accumulated stall time. *)

val update : t -> t_ms:float -> Effects.measurements -> t * verdict
(** Advance the stall watch with one frame's measurements. *)
