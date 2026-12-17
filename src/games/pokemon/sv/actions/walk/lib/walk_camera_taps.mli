(** The right-stick taps a steered meadow walk lays over its recorded sticks:
    toward a followed landmark, and up to the top pitch where the ground ahead
    is read. GamePilot's own. *)

type tap = { side : float; up : float; ms : int }
(** One tap: the right stick's side and up, held [ms]. *)

type follow = { landmark : Camera_aim.landmark; rate : Camera_aim.tap_rate }
(** A landmark the camera keeps at its target while the walk runs. *)

val to_top_pitch : tap
(** The camera held up to its top pitch. *)

val after_battle_pitch : tap
(** The top pitch from the level camera a battle leaves: a shorter hold. *)

val tap_for : follow -> Camera_aim.sighting list -> tap option
(** The tap that brings the landmark to its target, when it is seen and off. *)

val with_tap :
  tap ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The moves with the right stick held to the tap for their first [tap.ms]. *)

val camera_lead_ms : Sv_rules.Walk_args.stick_move list -> int
(** Leading right-stick duration in [moves], in ms. *)

val swing_end : at:float -> Sv_rules.Walk_args.stick_move list -> float
(** When the camera stops swinging, for moves sent at [at] that start with the
    recording's own camera turn: a landmark read before is not answered. *)

val tap_end : at:float -> tap option -> float
(** When the camera stops swinging after a tap sent at [at]. *)

val text : tap -> string
(** The tap, for the log. *)
