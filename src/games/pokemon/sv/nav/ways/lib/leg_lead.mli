(** Where one leg of a route ({!Sv_rules.Route_legs}) leads the player, by what
    the pictures show: its landmark, or else between what is on its two sides (a
    wall, or the river it runs down to), or by the one of them that shows.

    A landmark that does not show is searched for after 10 seconds with nothing
    to lead: 3 seconds of looking to the side of the picture it was on, then as
    long to the other. One to be passed that last led straight on, or on its own
    side, has been passed by then: no search. GamePilot's own. *)

type t
(** A leg being run. *)

val start : Sv_rules.Route_legs.leg -> came:float -> t
(** From where the player ran with this heading before. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. A heading is the middle one of at
    least three readings within a second. What is beside the way counts once the
    camera is half round to the side the leg sets off to; where it leads within
    10 degrees of the camera, the heading is the camera's. *)

val in_vain : t -> bool
(** Its landmark never led, and the search for it has ended: first to the side
    the leg sets off to, or else to the right, and then to the other. *)

val heading : t -> float
(** Where to run, in degrees: past a landmark, the end of it on the open side.
    With nothing read yet, on as before, or square to the side the leg sets off
    to: half round first if it runs to or past a landmark, and square after 3
    seconds of looking to that side. With nothing read any more, on by the last.
*)
