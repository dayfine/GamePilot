(** An SV walk as a plan writes it: legs, each a camera heading and a time with
    the stick up, then optionally forward until a dialog box. The legs and the
    walk to the dialog are those of the fork's tutorial checkpoints
    (PokemonSV_AutoStoryTools.cpp, PokemonSV_WorldNavigation.cpp); the fork
    turns the camera by radians from the minimap's N, these by compass degrees.
    Pure: [Sv_plan_format]'s [Walk_decode] reads it from a plan. *)

type leg = Engine_rules.Stick_leg.t = {
  angle_deg : float;
      (** The camera's heading, compass degrees clockwise from north, turned to
          by the minimap's N before the walk. *)
  walk_ms : int;
      (** How long the stick is held up after, 400 ms released; 0 for none. *)
}
(** One leg of a walk: the camera turned, then the stick up. *)

(** How the walk goes forward until the dialog, as the fork's walks choose. *)
type mode =
  | Directional  (** A plan's ["directional"], the default: the stick only. *)
  | Directional_spam_a
      (** A plan's ["directional_spam_a"]: the stick held while A is mashed. *)

(** What ends the walk after its legs. *)
type until =
  | Dialog of mode
      (** A plan's ["end": "dialog"]: forward until a dialog box shows. *)

type t = {
  legs : leg list;
      (** Played in order; each leg after the first is skipped once the talk has
          started (a dialog box, or no overworld). *)
  until : until option;  (** [None]: the legs alone. *)
}
(** A walk event's args. *)

val mode_name : mode -> string
(** ["directional"] or ["directional_spam_a"], as a plan writes it. *)

val mode_of_name : string -> mode option
(** {!mode_name} read back. *)

val to_string : t -> string
(** ["walk [146.86, 3200] [58.05, 0] until dialog directional_spam_a"]: the legs
    as the plan writes them, then the end and its mode. *)
