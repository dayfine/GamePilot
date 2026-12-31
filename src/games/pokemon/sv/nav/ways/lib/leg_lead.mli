(** Where one leg of a route ({!Sv_rules.Route_legs}) leads the player, by what
    the pictures show: its landmark; else what is beside it (a wall, or the
    river it runs down to); with neither named, from bare ground the grass it
    ends on. A wall alone 10 degrees past the river only turns one back.

    A landmark that does not show is searched for after 10 seconds with nothing
    to lead: 3 seconds of looking to the side of the picture it was on, then as
    long to the other. One to be passed that last led straight on, or on its own
    side, has been passed by then: no search. GamePilot's own. *)

type t
(** A leg being run. *)

val start : ?seen:float -> Sv_rules.Route_legs.leg -> came:float -> t
(** From where the player ran with this heading before. [seen]: where its
    landmark led already ({!Landmarks_seen}), to run to at once. One to be
    passed is then searched for as well if it is not read again. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. A heading is the middle one of at
    least three readings within a second. What is beside the way counts once the
    camera is half round to the leg's side, or to what was [seen]; within 10
    degrees of it, it leads as the camera looks. A river cut off is left out. *)

val beside :
  Sv_rules.Route_legs.leg ->
  Way_shown.t ->
  Sv_rules.Route_legs.side ->
  float option
(** Where the wall or river on this side of the leg leads in this picture.
    [None] for a drop or a fence, which no reader shows. *)

val in_vain : t -> bool
(** Its landmark never led, and the search for it has ended: first to the side
    the leg sets off to, or else to the right, and then to the other. *)

val heading : t -> float
(** Where to run, in degrees. Nothing read: on by the last, if any led, or as
    before, or square to the side the leg sets off to (half round for the first
    3 seconds of looking there, if it runs to or past a landmark). In a search:
    where it looks. Past a landmark: by its end on the open side. *)

val is_turning : t -> bool
(** On the way round to where the leg leads: what shows beside the player is not
    yet the leg's. *)

val leads_alone : t -> bool
(** Turning, looking for the leg's landmark, or led by it or to the grass the
    leg ends on: the way between the sides does not count. *)
