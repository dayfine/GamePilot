(** The landmark of the leg to come, seen while the leg before it is still run:
    by the time that leg begins, a turn may have taken it out of view.
    GamePilot's own. *)

type t
(** What was seen of it so far. *)

val nothing : t
(** Not seen yet. *)

val look : t -> next:Sv_rules.Route_legs.leg option -> Way_shown.t -> t
(** After this picture, the next in time, with this leg to come. *)

val heading : t -> at_ms:float -> float option
(** Where it led last: the middle one of at least three readings within a
    second, no more than 10 seconds before this time. *)
