(** GamePilot's own: where a walk led by its legs ({!Sv_rules.Route_legs}) runs
    next, always ahead: to where its leg leads, nearer the leg's wall
    ({!Sv_ways.Wall_beside}) or round rock close ahead ({!Sv_ways.Round_rock}).
    No place is read or counted on.

    A search for a leg's landmark in vain ({!Sv_ways.Leg_lead.in_vain}) sets the
    walk back a leg, then two, then three; the leg goes on once its landmark
    surely shows. After that it gives up, by the leg's name. *)

type t
(** A walk's legs, and how far it has come. *)

type read =
  leg:Sv_rules.Route_legs.leg ->
  Sv_place.Walk_estimate.t ->
  Effects.measurements ->
  Sv_ways.Way_shown.t option
(** What the newest picture that was read shows, its headings the estimate's;
    [None] before the first. It may give the same one again. The walk is on this
    leg, but every landmark of the route is to be looked for: one seen early or
    lost before counts too. *)

val make : Sv_rules.Route_legs.t -> read:read -> heading:float -> t
(** Before the first step of the first leg, the camera at this heading. *)

val leg : t -> Sv_rules.Route_legs.leg option
(** The leg the walk is on; [None] after the last one's end. *)

val opening : t -> Sv_motion.Goal_walk.pose -> Sv_ways.Planned_path.t
(** The walk's first seconds from here, before anything is read. *)

val source : t -> camera:Way_source.camera -> Way_source.t
(** The walk's way. A new stretch comes when the way to run leads elsewhere than
    the sticks sent, when they run out and after a flee. A leg is given up after
    two minutes without battles. The slope and what lies beside the way are the
    leg's, less a wall where the ground is open ({!Sv_ways.Open_beside}). *)
