(** The run on past a route's last place: a scene is met a little before that
    place or past it, as the place read may be off. GamePilot's own. *)

val run_ms : float
(** How long it lasts. *)

val path : Walk_so_far.t -> Way_start.t -> Sv_ways.Planned_path.t option
(** Straight on, the way the route comes to its last place, when a way that
    starts there starts at the route's end ({!Sv_place.Route_progress.at_end});
    [None] elsewhere. It does not look at the ground. *)

val goes_on :
  Walk_so_far.t ->
  Sv_place.Walk_estimate.t ->
  t_ms:float ->
  believed:bool ->
  bool
(** Whether it runs by now and is to be left so. A place just [believed] ends it
    when there is still way to go ({!Sv_place.Route_progress.to_go}): the count,
    or a flee's landing, had the player at the end too early. *)

val is_over : Walk_so_far.t -> t_ms:float -> bool
(** Whether it has lasted its time; [false] when none was laid. *)
