(** Which leg of its route ({!Sv_rules.Route_legs}) the player is on, by what
    the pictures show. The player runs on all the while: nothing here asks for a
    stop. GamePilot's own. *)

type t
(** How far the walk has come. *)

val start : Sv_rules.Route_legs.leg list -> t
(** On the first leg. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. A leg is over once its end has shown
    for 0.7 s in every picture that tells, no two of them more than 0.6 s apart.
    A leg that a scene ends stays the last: the scene ends the walk. *)

val back : t -> by:int -> t
(** On the leg this many before, or else on the first, as if it began here.
    Never back over a leg whose end names the ground that comes first ([after]):
    the player ran from that onto the other, so it did not end too early. *)

val leg : t -> Sv_rules.Route_legs.leg option
(** The leg the player is on; [None] after the last one's end. *)

val passed_camera : t -> float option
(** Camera heading when a [Passed _] leg's landmark was last seen. *)
