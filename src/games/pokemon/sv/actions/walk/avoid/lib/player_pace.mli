(** How fast the player moves on the walk's plane, evened out over about half a
    second: a Pokémon read too near seems to move by a share of it. GamePilot's
    own. *)

type t
(** The player's last place and the speed so far. *)

val unknown : t
(** Before the walk's first place: no speed. *)

val moved : t -> at:float * float -> dt:Units.Time_duration.t -> t
(** The player is at this place [dt] after the last. After a step of a second's
    running or more, no speed is known. *)

val carried :
  from:Sv_motion.Plane_frame.t -> onto:Sv_motion.Plane_frame.t -> t -> t
(** The same when the walk's plane is laid anew: as it was from [from], it is
    from [onto]. *)

val speed : t -> float * float
(** Along the plane and across it, 1 being the player's run. *)

val beyond : float * float -> float * float -> float
(** [beyond pace speed]: how much of a Pokémon's [speed] is left once the part
    along the player's [pace] is taken off, up to nine tenths of that pace. A
    speed against the pace, or across it, is left whole, and so is any while the
    player hardly moves. *)
