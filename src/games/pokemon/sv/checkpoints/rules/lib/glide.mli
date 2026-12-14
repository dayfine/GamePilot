(** One glide on Koraidon or Miraidon, as the hand drives it
    (15.02-ride-glide-to-glaseado-watchtower): face a compass heading, wait, B
    to jump off the ledge, B again in the air to open the glider, then forward
    until the time is up. GamePilot's own; the fork has no glide.

    The two B presses are built here, never written by hand, so a plan cannot
    drop the one that opens the glider. Times count from the glide's start,
    after the turn: as the drive's frames measure them. *)

type t = private {
  face_deg : float;  (** Compass heading the camera turns to first. *)
  pre_ms : int;  (** Stick neutral before the jump. *)
  open_ms : int;  (** When the second B (the glider) starts. *)
  total_ms : int;  (** When the forward hold ends. *)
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
  face_deg:float ->
  pre_ms:int ->
  open_ms:int ->
  total_ms:int ->
  (t, string) result
(** A glide, or why not: [face_deg] a heading from 0 up to 360, [pre_ms]
    non-negative, [open_ms] at least {!min_release_ms} after the jump's end, and
    [total_ms] after the glider's press. *)

val moves : t -> Walk_args.stick_move list
(** The glide's timed stick moves after the turn: [pre_ms] neutral, the jump,
    forward, the glider's press at [open_ms], forward to [total_ms]. *)

val walks : t -> Walk_args.t * Walk_args.t
(** The two walks it plays: the turn (a ride's [[face_deg, 0]] leg), then
    {!moves} as [timed_sticks] that fail on a wild battle ([Abort]): a glide
    cannot resume in the air. *)

val to_string : t -> string
(** ["glide face 142 (pre 100ms, open 780ms, total 12600ms)"]. *)
