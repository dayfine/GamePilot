(** The roamer search's walks ({!Roamer_round}) on pokefirered's Route 7, Route
    7 east gate and Celadon City layouts: through the gate's west door, up to
    the grass and back, and from Celadon's Fly spot to the door. Tile by tile,
    as {!Tap_walk}. Not in the fork. *)

val round_steps : int
(** 10: the Repel steps of one round, the two warps counted. *)

val fly_steps : int
(** 35: the Repel steps from Celadon's Fly spot to the gate's door. *)

val walk_up : unit -> bool
(** From the gate's door (15, 10) four up to the grass (15, 6); true when a
    battle's first flash stopped the walk. *)

val walk_down : unit -> bool
(** From (15, 6) four down to the gate's door; true when a battle's first flash
    stopped the walk. *)

val walk_from_fly_spot : unit -> bool
(** From Celadon's Fly spot (48, 12) to the gate's door on Route 7; true when a
    battle's first flash stopped the walk. *)

val enter_gate : unit -> bool
(** East on the door until the screen fades, then the gate shows: false when no
    fade comes. *)

val leave_gate : unit -> bool
(** West on the gate's warp until the screen fades, back onto Route 7's door
    tile: false when no fade comes. *)

val inside_step : int -> unit
(** The [i]th step inside the gate, off its warp tile and back in turn: a Repel
    step that warps nowhere. *)
