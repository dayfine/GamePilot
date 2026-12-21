(** Reader: the player's column on a Pokemon Center's first floor
    (LAYOUT_POKEMON_CENTER_1F), from where the room's west edge falls on screen:
    the camera keeps the player in screen column 7, so the black west of map x =
    0 fills screen columns 0 to [6 - x]. GamePilot's own, read on the row the
    stairs come down to (y = 6). Reads x = 1 to 6; from x = 7 on the wall is off
    the picture. *)

val probes : Wire.probe_spec list
(** One small box per screen column 0 to 6, at row 0.36 of the picture (two
    tiles above the player). *)

val dark_max_sum : float
(** A box whose mean channel sum is at most this is the black beyond the room.
*)

val light_min_sum : float
(** A box whose mean channel sum is at least this is the room's floor or wall.
*)

val column_id : int -> string
(** The probe id of screen column [c] (0 to 6). *)

val player_x : Effects.measurements -> int option
(** The player's map x (1 to 6) when the columns read as black from the
    picture's left edge, then floor to column 6; [None] for any other look (x =
    7 or more, outdoors, a fade, a menu). *)
