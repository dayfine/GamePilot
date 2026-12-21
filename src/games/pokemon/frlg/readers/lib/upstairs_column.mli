(** Reader: the player's column on a Pokemon Center's second floor
    (LAYOUT_POKEMON_CENTER_2F), from where the room's right edge falls on
    screen: the camera keeps the player in screen column 7, so the edge (map x =
    15, black beyond) shows at column [22 - x]. GamePilot's own; the Direct
    Corner attendant stands above x = 10. Reads x = 8 to 13. *)

val probes : Wire.probe_spec list
(** One small box per screen column 8 to 14, on the floor's row 0.6 of the
    picture (below the counter, above any text box), color stats every frame. *)

val dark_max_sum : float
(** A box whose mean channel sum is at most this is the black beyond the room
    (black is near 0; the floor is above 500). *)

val light_min_sum : float
(** A box whose mean channel sum is at least this is the room's floor or wall.
*)

val column_id : int -> string
(** The probe id of screen column [c] (8 to 14). *)

val player_x : Effects.measurements -> int option
(** The player's map x (8 to 13) when the columns read as floor, then black from
    one column to the picture's right edge; [None] for any other look (outdoors,
    a fade, a full-screen menu, west of x = 8). *)
