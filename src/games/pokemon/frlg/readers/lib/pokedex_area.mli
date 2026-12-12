(** Reader: a species' AREA page in the Pokédex (pret pokefirered
    src/pokedex_area_markers.c), which Kanto route its red marker covers. A
    roamer's page marks its current route only (src/wild_pokemon_area.c). New:
    the fork reads no AREA page. Switch frames only (the green Pokédex; one page
    each with Raikou on Route 5 and Route 10): a marked box's share 1.0, any
    other's at most 0.39, against {!min_marker_share}, on shifted frames. *)

val probes : Wire.probe_spec list
(** Every probe the readers below need. *)

val area_shown : Effects.measurements -> bool
(** The Kanto map of an AREA page: its brown sea and tan land in place. *)

val area_unknown : Effects.measurements -> bool
(** The map with the AREA UNKNOWN banner over it. *)

val marked_routes : Effects.measurements -> int list
(** The routes (1 to 25, ascending) whose box the marker fills; [[]] off the map
    or under the banner. Route 21 is its north and south together. *)

val roamer_route : Effects.measurements -> int option
(** The one marked route, as a roamer's page shows it; [None] for none or
    several. *)

(** {1 Thresholds} *)

val marker_x : float
(** Where pret's marker offsets start on the screen: x 104... *)

val marker_y : float
(** ...and y 32 (the markers' sprite in CreatePokedexAreaMarkers). *)

val brown : Wire.rgb
(** The sea's colour: (132, 104, 54) on the Switch. *)

val tan : Wire.rgb
(** The land's colour: (172, 153, 91). *)

val max_channel_gap : float
(** A map box: each channel's mean within this of its colour... *)

val max_stddev_sum : float
(** ...and flat. *)

val max_banner_stddev_sum : float
(** The banner's white ({!Solid_color.is_white}) may be this uneven: the blend's
    edge crosses its box. *)

val red : Color_count.range
(** The marker blended over land, sea and roads. *)

val min_marker_share : float
(** A route is marked when that red fills at least this share of its box. *)
