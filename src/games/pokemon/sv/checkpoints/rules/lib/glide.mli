(** One glide on Koraidon or Miraidon: face a compass heading, wait, B to jump
    off the ledge, B again in the air to open the glider, then forward until the
    time is up, bending to each of [turns] on the way. GamePilot's own; the fork
    has no glide. The B presses are built here, so a plan cannot drop the one
    that opens the glider. Times count from the glide's start, after the turn.
*)

type turn = {
  at_ms : int;  (** When the stick turns, from the glide's start. *)
  heading_deg : float;  (** The compass heading it points from then on. *)
}
(** A change of heading in the air. *)

type t = private {
  face_deg : float;  (** Compass heading the camera turns to first. *)
  pre_ms : int;  (** Stick neutral before the jump. *)
  open_ms : int;  (** When the second B (the glider) starts. *)
  total_ms : int;  (** When the forward hold ends. *)
  turns : turn list;  (** Headings after the start, in time order. *)
}
(** A glide whose presses fit in its time ({!make}). *)

val default_pre_ms : int
(** 100 ms: the drives waited 92 to 121 ms before the jump. *)

val jump_ms : int
(** 140 ms of B for the jump, stick forward (the drives held 129 to 161). *)

val open_press_ms : int
(** 100 ms of B that opens the glider (the drives held 97 to 127). *)

val min_release_ms : int
(** 100 ms with B up between the jump and the glider's press, so they stay two
    presses. *)

val make :
  ?turns:turn list ->
  face_deg:float ->
  pre_ms:int ->
  open_ms:int ->
  total_ms:int ->
  unit ->
  (t, string) result
(** A glide, or why not: [face_deg] a heading from 0 up to 360, [pre_ms]
    non-negative, [open_ms] at least {!min_release_ms} after the jump's end,
    [total_ms] after the glider's press, and each of [turns] (none by default) a
    heading after [pre_ms], before [total_ms] and after the turn before it. *)

val moves : ?camera_deg:float -> t -> Walk_args.stick_move list
(** The glide's timed stick moves: [pre_ms] neutral, the jump, the glider's
    press at [open_ms], then full tilt toward the face or the last turn's
    heading, seen from the camera at [camera_deg] ([face_deg] by default), to
    [total_ms]. *)

val steer : face:float -> float -> float * float
(** [steer ~face heading]: the left stick at full tilt toward the compass
    [heading] seen from a camera at compass [face] (straight on is (0, 1)). *)

val mount : Walk_args.t
(** A ride with no legs: on Koraidon or Miraidon, the camera left as it is. *)

val fly : camera_deg:float -> t -> Walk_args.t
(** {!moves} from the camera at [camera_deg] as [timed_sticks] that fail on a
    wild battle ([Abort]): a glide cannot resume in the air. The stick points
    each heading from where the camera looks, so the camera need not turn. *)

val walks : t -> Walk_args.t * Walk_args.t
(** The turn (a ride's [[face_deg, 0]] leg), then {!fly} from [face_deg]: the
    glide with the camera turned first. *)

val to_string : t -> string
(** ["glide face 159 (pre 100ms, open 884ms, total 12434ms, turns 141 at 600ms,
     118 at 2850ms)"]. *)
