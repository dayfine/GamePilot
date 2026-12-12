(** The roamer search's walks ({!Roamer_round}) on pokefirered's Pallet Town and
    rival's house layouts: out of the house door, to Route 1's first grass tile,
    back to the door and into the house, and from Pallet Town's Fly spot to the
    door. Tile by tile, as {!Tap_walk}. Not in the fork. *)

val round_steps : int
(** 28: the Repel steps of one round, the door's three counted. *)

val fly_steps : int
(** 12: the Repel steps from the Fly spot into the house. *)

val walk_out : unit -> unit
(** From the step out of the door (15, 8): three left, nine up to Route 1's (12,
    39). *)

val walk_back : unit -> unit
(** From Route 1's (12, 39): ten down, three right to (15, 9), below the door.
*)

val walk_from_fly_spot : unit -> unit
(** From the Fly spot (6, 8): nine right to (15, 8), below the door. *)

val enter : unit -> bool
(** Up into the door until the screen fades, then the house shows: false when no
    fade comes. *)

val leave : unit -> bool
(** Down onto the mat inside until the screen fades, then out of the door and
    its step down: false when no fade comes. *)

val inside_step : int -> unit
(** The [i]th step inside the house, up off the mat and down onto it in turn: a
    Repel step that warps nowhere. *)
