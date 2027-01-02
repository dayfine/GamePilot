(** Getting out of where something holds the player, as a corner between a rock
    and a wall: back into the open, a look all the way round, then on as before.
    GamePilot's own. *)

type t
(** The running since a leg last ended or a way out was over, and the way out
    while the player is on it. *)

val start : t
(** Before the first picture, and again whenever a leg ends. *)

val look :
  ?beside:Sv_rules.Route_legs.beside ->
  t ->
  Way_shown.t ->
  wanted:float ->
  known:bool ->
  t
(** After this picture, with the player wanted on this heading: lost once it has
    run for long and [gained] of {!Way_shown.t} is next to nothing. [known] ends
    the look round, not the way back. Skips directions over a close edge or
    toward a [can_fall] side named in [beside]. *)

val heading : t -> float option
(** Where to run on the way out; [None] while not lost. *)

val runs_as_wanted : t -> bool
(** Whether the player runs the way he is wanted: while not lost, and in the
    look ahead. *)

val beside : t -> Sv_rules.Route_legs.beside -> Sv_rules.Route_legs.beside
(** What lies beside the way he runs, given what lies beside the one he is
    wanted on: the other way round on the way back once the camera has turned
    within 90 degrees of it, nothing known in a look aside. *)
