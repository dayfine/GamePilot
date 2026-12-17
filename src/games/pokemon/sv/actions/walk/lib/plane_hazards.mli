(** The plane's hazards ({!Sv_rules.Goal_route.hazard}: rocks, rims, walls) in a
    straight's own frame, as {!Pokemon_dodge} keeps its place: along the
    straight's start heading and to its right, seconds of running; headings in
    degrees from along toward right. And how much room a heading keeps from
    them. GamePilot's own. *)

type t
(** The hazards, each a run of edges. *)

val none : t
(** No hazard known. *)

val in_frame :
  ?slack:float ->
  Sv_rules.Goal_route.hazard list ->
  from:Sv_rules.Goal_route.point ->
  heading:float ->
  t
(** The plane's hazards as seen from a straight that starts at [from] facing
    [heading] (the plane's degrees, clockwise from y). A rock's outline is
    closed. [slack]: how far the walk may be off where it reckons, seconds
    (default 0): a drop's room grows by it. *)

val keep : Sv_rules.Goal_route.hazard_kind -> float
(** The room a dodge keeps: 1 s from a drop, 0.5 s from a rock or wall (the
    route itself runs 0.6 s from 99.58's slab). *)

val margin :
  ?keep:float ->
  t ->
  at:Recorded_path.point ->
  heading:float ->
  horizon:float ->
  float
(** The least, over the hazards, of how near the way from [at] along [heading]
    for [horizon] seconds comes to it, less the room wanted: [keep] (default
    {!keep} of its kind), or the room the walk has now when it is already
    nearer. Not negative: the heading keeps its room, or at least comes no
    nearer. [infinity] with none. *)

val distance : t -> at:Recorded_path.point -> float
(** How far [at] is from the nearest hazard; [infinity] with none. *)
