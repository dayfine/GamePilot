(** The player keeps to the open way between a leg's two sides, like a driver to
    the road. GamePilot's own.

    While the sides run the same way: along them, in the middle of the open
    ground, and not straying from a wall. Once they part, or only the river is
    left, the way is open: along the river. After 3 s of that the wall no more
    turns the player on this leg. *)

type t
(** What was seen of the way lately, and where it leads. *)

val start : t
(** Nothing seen yet: there is no way to follow. *)

val look : t -> Way_shown.t -> t
(** Remembers what a picture shows of the sides and of the ground. *)

val begin_leg : t -> t
(** The next leg's way is not open yet. What was seen is kept. *)

val turning : t -> t
(** The player still turns to where the leg goes: the sides seen so far are not
    the leg's. *)

val anchor_of : came:float -> Sv_rules.Route_legs.leg -> float option
(** Fixed corridor anchor for a sideless/wall-led leg before side noise can
    shift [lead]; [None] for landmark-led legs. *)

val follow : ?anchor:float -> t -> Sv_rules.Route_legs.leg -> lead:float -> t
(** Takes the way for the leg, from all that is remembered. With neither side
    known it is the open ground about [lead]. [anchor] fixes the corridor center
    before a noisy first side reading can shift [lead]. *)

val leave : t -> t
(** Something else leads: there is no way to follow until the next [follow]. *)

val heading : t -> float option
(** Where to run. [None] until a leg's first [follow], and after [leave]. *)
