(** Getting out of where something holds the player, as a corner between a rock
    and a wall: back into the open, a look all the way round, then on as before.
    GamePilot's own. *)

type t
(** The running since a leg last ended or its landmark was last known, and the
    way out while the player is on it. *)

val start : t
(** Before the first picture, and again whenever a leg ends. *)

val look : t -> Way_shown.t -> wanted:float -> known:bool -> t
(** After this picture, with the player wanted on this heading. It is lost once
    it has gained next to no distance ({!Way_shown.t}) in all that running. What
    the leg looks for being [known] ends the look round, but not the way back.
    Neither runs on toward where the ground was just seen to end close by. *)

val heading : t -> float option
(** Where to run on the way out; [None] while not lost. *)

val runs_as_wanted : t -> bool
(** Whether the player runs the way he is wanted: while not lost, and in the
    look ahead. *)

val beside : t -> Sv_rules.Route_legs.beside -> Sv_rules.Route_legs.beside
(** What lies beside the way he runs, given what lies beside the one he is
    wanted on: the other way round on the way back, nothing known in a look
    aside. *)
