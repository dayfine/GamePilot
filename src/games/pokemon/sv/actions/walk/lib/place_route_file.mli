(** A route's [places.json], for {!Place_way}: [from] ([right], [ahead] and
    [heading]), where the walk starts; [places], each a [right] and an [ahead];
    [ground], each an [id], a [kind] and [points] of [[right, ahead]]; and
    [unplaced_s]. Distances are seconds of running on the plane of the maps the
    places are read in; the heading is in degrees to the right. *)

val read : string -> (Place_way.route, string) result
(** The file at this path. An error names the file and the field: one missing,
    unknown or no number, no place, a hazard of another kind than ["rock"],
    ["drop"] or ["wall"] or with fewer than two points. *)
