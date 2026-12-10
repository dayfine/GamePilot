(** The straight line a map walk rides between two points ({!Map_walk}): the
    ridden part of a hold, or a leg from the previous waypoint to the current
    one, which a plan lays along the road. A wild battle leaves the player where
    the ride stopped, on the ridden part's line; the walk takes a read off that
    line only on the map check ({!Dead_reckoning.after_battle}), and from a spot
    off the leg's line it rides back onto the line before it goes on to the
    waypoint, rather than straight across off-road ground.

    Ours: the fork's WorldNavigation never reads the player's position, so it
    has no line to rejoin. *)

type t = Stick_walk.Map_leg.point * Stick_walk.Map_leg.point
(** A line from its first point to its second, in map pixels. *)

val nearest : t -> Stick_walk.Map_leg.point -> Stick_walk.Map_leg.point
(** The line's point nearest the given one (an end when it lies past it). *)

val distance : t -> Stick_walk.Map_leg.point -> float
(** How far the point lies off the line, in map pixels. *)

val off_line_px : float
(** How far off the leg's line (8 px) a spot after a battle rides back onto it
    first: a few px over the minimap reader's repeat and a turn's heading error.
*)

val ahead_px : float
(** How far along the line past its nearest point (15 px) the walk rejoins it,
    so the ride back joins the road heading on rather than square to it. *)

val rejoin : t -> Stick_walk.Map_leg.point -> Stick_walk.Map_leg.point option
(** [rejoin line p]: where a walk at [p] rides first to get back on [line] (a
    leg from its first point to the waypoint, its second): {!ahead_px} along the
    line past its point nearest [p], when [p] lies over {!off_line_px} off it;
    [None] when [p] is on the line, or that point would reach the waypoint (then
    the walk heads to the waypoint itself). *)

val rejoin_waypoint :
  t ->
  Stick_walk.Map_leg.waypoint ->
  Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint option
(** [rejoin_waypoint line w p]: {!rejoin} as a waypoint of its own, named for
    [w] (["<w> (line)"]), with no stop radius beyond the physics' arrival. *)

val rejoin_text :
  Stick_walk.Map_leg.point option -> Stick_walk.Map_leg.waypoint -> string
(** The log line for a walk at the point riding back onto its leg's line at the
    waypoint. *)
