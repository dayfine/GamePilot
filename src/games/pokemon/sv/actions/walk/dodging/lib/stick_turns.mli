(** A wide-gap walk's left stick turned off its line, and when one turn follows
    another. GamePilot's own. *)

type turn_cfg = {
  min_turn_ms : float;
      (** a turn is held at least this long before another, but not when fleeing
          a "!", past the end of the room or against a rock *)
  min_turn_change_deg : float;
      (** a change of turn is at least this much, but a turn may always go back
          to 0 *)
  corridor_turn_change_deg : float;  (** the same while centring *)
  still : float;  (** a stick this small is a pause: nothing is run at *)
  flee_change_deg : float;
      (** the least change that turns at once, from a "!" or at the end of the
          room *)
}
(** When one turn follows another. *)

val tcfg : turn_cfg
(** The times and angles every dodging walk turns by. *)

val still : float
(** [tcfg.still]. *)

val pushed : float * float -> bool
(** Whether this stick moves the player: no less than {!still}. *)

val is_another : centring:bool -> deg:float -> float -> bool
(** Whether the turn asked for is far enough from the one held, [deg], to be
    another; going back to 0 always is. *)

val flees_at_once : was_fleeing:bool -> deg:float -> float -> bool
(** Whether a walk that runs from a "!" takes the turn asked for without
    waiting: not a small change, nor the other side while a run it was in as the
    batch began still lasts ([was_fleeing]). *)

val turned_moves :
  float ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The moves turned by this many degrees, each turned stick longer than 1
    shortened to 1. A turn of 0 leaves the moves as they are. *)

val presses :
  float ->
  Sv_rules.Walk_args.stick_move list ->
  (Wire.command list, string) result
(** {!turned_moves} as presses, by {!Sv_actions.Story_input.stick_move_presses}:
    a move of 0 ms is no press; a stick the daemon would refuse is an error. *)
