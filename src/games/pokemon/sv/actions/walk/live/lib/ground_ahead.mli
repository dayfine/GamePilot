(** The shape of the ground close ahead, by how the picture moves as the player
    runs ({!Sv_ground_shape}). GamePilot's own. *)

type t
(** What the last second of pictures showed. *)

val start : picture:Wire.box -> t
(** Before the first, of a game shown in this box of the picture. *)

val probes : t -> Wire.probe_spec list
(** What {!look} reads. *)

val look : t -> Sv_place.Walk_estimate.t -> Effects.measurements -> t
(** After this picture; the same if the daemon has read no new movement. *)

val near : t -> Sv_ways.Way_shown.near option
(** The ground of the newest movement read. *)
