(** Land or sea on a reference map ({!Gray_pgm}, the minimap's artwork): the sea
    is drawn flat, a gray of 120 to 150 that barely varies over a few px
    (south_province_six's sea 129 to 148, poco_path's likewise), while land
    varies or is lighter (the paths 160 to 190). Ground the rule cannot tell is
    called land: a steady ride refuses only reads it is sure lie in the sea. *)

val window_px : int
(** The half-width (3 px) of the square around the point that is looked at. *)

val sea_min_gray : float
(** The darkest mean gray (120) the sea is drawn in. *)

val sea_max_gray : float
(** The lightest mean gray (150) the sea is drawn in. *)

val sea_max_spread : float
(** The most the gray spreads (standard deviation 4) over the sea's window. *)

val on_land : Gray_pgm.t -> x:float -> y:float -> bool option
(** Whether the map shows land at [(x, y)] (map px): [Some false] when the
    window around it is drawn as the sea, [Some true] otherwise, [None] off the
    map. *)
