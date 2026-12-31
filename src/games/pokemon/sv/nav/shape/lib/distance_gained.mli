(** How far a running player really came, by the pictures alone: sticks tell
    nothing of a rock that holds the player. Lengths are as in {!Seen_points}.
    GamePilot's own. *)

type t
(** The run so far. Only the time between the pictures it was told of counts, so
    a battle adds none. *)

val start : t
(** Before the first. *)

val add : camera_at:(float -> Ground_points.camera) -> t -> Seen_points.t -> t
(** With this, the next in time. [camera_at] tells the camera's place by its
    tilt in degrees, down positive. Where next to no ground shows, as with a
    wall all over the view, the player is taken to stand. Pictures too far apart
    to compare add nothing, no time either, so what it tells stays as it was. *)

val in_ms : float -> t -> float option
(** The farthest the player was from here within this last time of running, up
    to {!kept_ms}; [None] before it has run so long. *)

val kept_ms : float
(** How much of the run is kept. *)
