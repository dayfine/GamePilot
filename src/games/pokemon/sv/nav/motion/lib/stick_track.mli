(** Where the sticks sent so far have the player at any daemon time, on open
    ground ({!Motion.on_foot}): the count a walk keeps between two places read
    from pictures. GamePilot's own. *)

type t
(** A place at a daemon time, and the sticks played from then on. *)

val start : t_ms:float -> Goal_walk.pose -> t
(** The player standing at this place at this time, no stick sent yet. *)

val sent : t -> t_ms:float -> Sv_rules.Walk_args.stick_move list -> t
(** These moves go out at this time, in the place of what was still to play. The
    places before it stay as they were. *)

val at : t -> float -> Goal_walk.pose
(** The place at this time; the starting place before the count's start. *)

val placed : t -> t_ms:float -> Goal_walk.pose -> t
(** The same sticks, but the player was here at this time. A time before the
    count's start is taken as its start. *)
