(** Land or sea at a point of a reference map ({!Gray_pgm}, the minimap's
    artwork). The sea is drawn as a wide field of one flat mid-gray: a point is
    sea when the square around it is that gray throughout. Tree clumps, roofs,
    plazas and the shore read as land, and so does sea within the square's
    half-width of the shore; a broad low terrace drawn in the sea's gray reads
    as sea. *)

val window_px : int
(** The half-width of the square around the point that is looked at: wider than
    a tree clump, so a clump's flat inside is not taken for the sea. *)

val sea_min_gray : float
(** The darkest mean gray of the square that is the sea. *)

val sea_max_gray : float
(** The lightest mean gray of the square that is the sea: darker than a town's
    flat plaza. *)

val sea_max_spread : float
(** The most the gray may spread (its standard deviation) over a square of the
    sea. *)

type square = { mean : float; spread : float }
(** The gray of the square around a point: its mean and standard deviation. *)

val square : Gray_pgm.t -> x:float -> y:float -> square option
(** The square around [(x, y)] (map px), clipped to the map; [None] off the map.
*)

val is_sea : square -> bool
(** Whether the square is drawn as the sea: its mean within the sea's grays and
    its spread at most {!sea_max_spread}. *)

val on_land : Gray_pgm.t -> x:float -> y:float -> bool option
(** Whether the map shows land at [(x, y)] (map px): [Some false] when the
    square around it is drawn as the sea, [Some true] otherwise, [None] off the
    map. *)
