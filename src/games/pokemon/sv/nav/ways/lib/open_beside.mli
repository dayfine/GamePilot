(** Whether the wall a leg names is close, by the ground read ahead: a leg's
    wall may stand far off where the way is wide. GamePilot's own. *)

type t
(** The last ground that was seen at all. *)

val start : t
(** Nothing seen yet. *)

val look : t -> Way_shown.t -> t
(** With one more picture. *)

val without :
  t -> at_ms:float -> Sv_rules.Route_legs.beside -> Sv_rules.Route_legs.beside
(** What lies beside the way, less a wall on a side where the ground was seen
    lately to go on. *)
