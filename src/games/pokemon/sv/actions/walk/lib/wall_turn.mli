(** A planned walk's turn from a rock or a wall it is pressed against:
    {!Turn_from_wall} over {!Visual_stall}, kept from picture to picture while
    the walk's sticks change. It plays over them, and they go on after it from
    where the player is then. GamePilot's own. *)

type t
(** The ground's motion so far and the turn under way. *)

val start : t
(** Nothing read and no turn. *)

val look : t -> t_ms:float -> Turn_from_wall.steering -> Visual_stall.bands -> t
(** A picture of the overworld, and who has the sticks on it. After half a
    second without one, as in a battle or a scene, it begins anew. *)

val deg : t -> float
(** The turn under way, degrees right; 0 when there is none. *)

val turning : t -> bool
(** Whether there is one. *)

val stands_since : t -> float option
(** Since when the ground is still though the sticks push; [None] when it moves.
*)

val turned_since : t -> known_ms:float -> bool
(** Whether a turn is under way or ended after this time: a way worked out from
    what was known then begins where the player never came. *)

val on_new_line : t -> turn:float -> t
(** The way run is kept on a line of another direction
    ({!Turn_from_wall.on_new_line}). *)

val text : t -> string
(** The side and both bands' readings, for the log. *)
