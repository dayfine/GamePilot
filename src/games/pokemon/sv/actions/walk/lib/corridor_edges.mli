(** Converts a live {!Sv_readers.Corridor_surface.reading} into walking-view
    {!Edge_sectors.t} obstacles for {!Sv_avoid.Pokemon_dodge}, so a corridor
    walk steers away from walls, boulders and cliff edges where the walkable
    surface drops out. GamePilot's own. *)

val edge_sectors : Sv_readers.Corridor_surface.reading -> Edge_sectors.t
(** Maps each sector's floor coverage into {!Edge_sectors.what}: when a side
    sector falls below the walkable floor threshold while another sector is
    open, marks that side as a close {!Edge_sectors.Wall} so dodging steers
    toward the open side. *)

val rocks :
  Sv_readers.Corridor_surface.reading -> Sv_avoid.Overworld_camera.pokemon list
(** {!edge_sectors} converted to obstacle points via {!Edge_sectors.rocks}. *)

val far_band_luma : Sv_readers.Gray_pgm.t -> float * float * float
(** Mean brightness [(left, centre, right)] of the lower half of a
    {!Sv_readers.Far_band} frame. *)

val far_band_open_side : Sv_readers.Gray_pgm.t -> float
(** [+1.] when the right side of the upper-mid band is at least as bright as the
    left, [-1.] when the left side is brighter. *)

val far_band_mad : Sv_readers.Gray_pgm.t -> Sv_readers.Gray_pgm.t -> float
(** Mean absolute pixel difference (0..255) between two equal-sized
    {!Sv_readers.Far_band} frames. *)

type centre_state
(** Smoothed lateral floor balance and cumulative per-leg camera yaw budget for
    proportional corridor centring. *)

val empty_centre : centre_state
(** Initial unseeded centring state at the start of a corridor leg. *)

val centre_step :
  centre_state -> Sv_readers.Corridor_surface.reading -> centre_state * float
(** Updates the smoothed balance from a {!Sv_readers.Corridor_surface.reading}
    and returns the quantized proportional centring turn in degrees (positive
    right, negative left). *)

val centre_camera_tap :
  centre_state -> (centre_state * Walk_camera_taps.tap) option
(** Returns a gentle right-stick camera tap toward the open side when the
    smoothed balance stays strongly asymmetric within the per-leg yaw budget. *)

val clamp_away_from_wall : Sv_readers.Corridor_surface.reading -> float -> float
(** Caps a wild-Pokémon dodge inside a corridor and blocks steering into a
    narrowing wall side while the opposite side remains open. *)
