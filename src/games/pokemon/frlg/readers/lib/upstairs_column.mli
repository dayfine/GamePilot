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
(** A box is the room's floor or wall when its mean channel sum is at least this
    and its color passes {!floor_min_red_over_blue} or
    {!wall_min_blue_over_red}. *)

val floor_min_red_over_blue : float
(** The cream floor's red mean is at least this far above its blue mean. *)

val wall_min_blue_over_red : float
(** The blue wall's blue mean is at least this far above its red mean; the Trade
    Center's steps, a duller blue, stay under it. *)

val columns : int list
(** The screen columns read: 8 to 14. *)

val column_id : int -> string
(** The probe id of screen column [c] (8 to 14). *)

val player_x : Effects.measurements -> int option
(** The player's map x (8 to 13) when the columns read as floor, then black from
    one column to the picture's right edge; [None] for any other look (outdoors,
    a fade, a full-screen menu, the Trade Center, west of x = 8). *)
