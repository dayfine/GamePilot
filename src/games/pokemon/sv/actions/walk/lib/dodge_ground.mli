(** The ground beside a wide-gap walk in a frame: the walk centred on it when it
    does not dodge, and kept off a wall or a drop ({!Ground_centering}).
    GamePilot's own. *)

open Dodge_walk

val apply : setup -> watch -> state:state -> t_ms:float -> seen -> unit
(** The watch's turn after a frame that shows the ground, as it is after one
    that does not. *)

val apply_last :
  setup -> watch -> state:state -> t_ms:float -> want:float -> unit
(** The same between two looks, on the ground seen last: a turn that centres on
    it holds, else [want] is taken, kept off its hazards. *)

val centring : setup -> watch -> bool
(** Whether the turn centres the walk on the ground. A planned walk is centred
    only well off its line: the line itself is proven ground. *)

val fell : Dodge_walk.setup -> Dodge_walk.watch -> bool
(** The player has been out of the picture for long; never asked of a planned
    walk. *)
