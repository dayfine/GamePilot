(** The ground not to run on that a walk has seen (a rock, a wall, a drop's
    edge), as points on its line's plane, and how near a heading comes to it.
    Distances are seconds of running. GamePilot's own. *)

type points = Sv_nav.Recorded_path.point list
(** On the line's plane. *)

val add : points -> walk:Sv_nav.Recorded_path.point -> points -> points
(** The ground known, with these points seen from this place: near points become
    one, and what lies far behind the walk is forgotten. *)

val margin : points -> walk:Sv_nav.Recorded_path.point -> heading:float -> float
(** How far the way from this place at this heading, in degrees, stays from the
    nearest point, less the room it needs; infinity with none known. *)
