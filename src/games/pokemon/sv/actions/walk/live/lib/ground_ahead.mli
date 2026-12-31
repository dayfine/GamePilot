(** The shape of the ground close ahead, and how far the player really came, by
    how the picture moves as they run ({!Sv_ground_shape}). GamePilot's own. *)

type t
(** What the last second of pictures showed of the ground, and where the player
    came by in the last {!Sv_ground_shape.Distance_gained.kept_ms} of running.
*)

val start : picture:Wire.box -> t
(** Before the first, of a game shown in this box, which must be the whole
    picture: the daemon reads movement in no other. *)

val held : t -> Wire.probe_spec list
(** The picture's movement, which {!look} reads. Its first result comes only
    after two pictures: hold it for the whole walk, not race by race, or each
    change of sticks waits for it. *)

val probes : t -> Wire.probe_spec list
(** What else {!look} reads. *)

val look :
  t ->
  Sv_place.Walk_estimate.t ->
  Effects.measurements ->
  t * Sv_place.Walk_estimate.t
(** After this picture of the overworld, and the estimate told how far the
    camera was seen to turn, where most of the picture agrees on it. Movement
    counts only between two pictures no older than the first since the start or
    since {!hidden}. *)

val hidden : t -> t
(** After a picture that shows no overworld, as in a battle: the ground seen
    before it is forgotten. *)

val near : t -> Sv_ways.Way_shown.near option
(** The ground of the newest movement read since the start or since {!hidden}.
*)

val gained : t -> float option
(** See {!Sv_ways.Way_shown.t}. Kept through a battle, which adds nothing. *)
