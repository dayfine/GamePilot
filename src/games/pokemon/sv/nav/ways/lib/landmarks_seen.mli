(** Where the landmarks of a route were seen last, whichever leg was run: by the
    time a leg needs one, a turn may have taken it out of view. GamePilot's own.
*)

type t
(** What was seen of them so far. *)

val nothing : t
(** None seen yet. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. *)

val lead : t -> Sv_rules.Route_legs.leg -> at_ms:float -> float option
(** Where this leg's landmark led last: the middle one of at least three
    readings within a second, no more than 10 seconds before this time. *)

val shows : t -> Sv_rules.Route_legs.leg -> at_ms:float -> bool
(** Whether it led so within the last second. *)
