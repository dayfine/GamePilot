(** Ground that rises alike whichever way one looks: the level ground at the
    foot of a slope, seen by a player still running down it, whose own ground
    counts as level. A rock stands above the ground beside it. GamePilot's own.
*)

val taken_out : Ground_points.point list -> Ground_points.point list
(** The points without the rise that is the middle one of all ways at each
    distance, as far as a player could run up it. *)
