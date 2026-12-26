(** The ground beside a wide-gap walk in a frame: the walk centred on it when it
    does not dodge, and kept off a wall or a drop ({!Ground_centering}).
    GamePilot's own. *)

open Dodge_walk

val apply : watch -> state:state -> t_ms:float -> seen -> unit
(** The watch's turn after a frame that shows the ground, as it is after one
    that does not. *)
