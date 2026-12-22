(** Walkable corridor floor coverage in the three lower sectors (left, centre,
    right) of the walking camera's view, parameterized by Area Zero surface
    palette ({!surface}). Used both to feed live obstacle/drop sectors to
    steering and to detect surface transitions (e.g. grass onto rocky ramp,
    grass into blue cave stone). GamePilot's own. *)

(** Walkable Area Zero floor palette. *)
type surface =
  | Grass  (** Sunlit and shaded meadow grass. *)
  | Rock_trail  (** Neutral grey-brown rocky ramps and canyon bridges. *)
  | Cave_stone  (** Crystal Cavern slate-blue stone floor. *)

type reading = {
  left : float;  (** Left sector share matching the surface, in [0..1]. *)
  centre : float;  (** Centre sector share matching the surface, in [0..1]. *)
  right : float;  (** Right sector share matching the surface, in [0..1]. *)
}
(** Per-sector floor shares on one frame. *)

val surface_of_string : string -> surface option
(** ["grass"], ["rock_trail"], or ["cave_stone"]. *)

val surface_to_string : surface -> string
(** Canonical plan-JSON name for [surface]. *)

val probes : picture:Wire.box -> surface -> Wire.probe_spec list
(** Three [core.find@1] HSV probes (left, centre, right lower walking sectors)
    for [surface]. *)

val read : surface -> Effects.measurements -> reading
(** Sector shares on one frame; missing probes read [0.]. *)

val ahead_present : ?min_share:float -> reading -> bool
(** Whether the centre sector meets [min_share] (default [0.25]), indicating the
    player is entering or walking on that surface. *)
