(** Converts live corridor perception ({!Sv_readers.Corridor_surface.reading} and
    {!Sv_readers.Far_band} upper-mid brightness) into walking-view
    {!Edge_sectors.t} obstacles for {!Pokemon_dodge}, so a corridor walk stays
    centred away from walls, boulders and cliff edges. GamePilot's own. *)

val edge_sectors : Sv_readers.Corridor_surface.reading -> Edge_sectors.t
(** Maps each sector's floor coverage into {!Edge_sectors.what}: when a side
    sector falls below the walkable floor threshold while another sector is
    open, marks that side as a close {!Edge_sectors.Wall} so dodging steers
    toward the open side. *)

val rocks : Sv_readers.Corridor_surface.reading -> Overworld_camera.pokemon list
(** {!edge_sectors} converted to obstacle points via {!Edge_sectors.rocks}. *)

val far_band_luma : Sv_readers.Gray_pgm.t -> float * float * float
(** Mean brightness [(left, centre, right)] of the lower half ([y = 20%..44%])
    of a 160x40 {!Sv_readers.Far_band} frame. *)

val far_band_open_side : Sv_readers.Gray_pgm.t -> float
(** [+1.] when the right side of the upper-mid band is at least as bright as
    the left, [-1.] when the left side is brighter. *)

val far_band_rocks : Sv_readers.Gray_pgm.t -> Overworld_camera.pokemon list
(** Wall obstacles from a dark cliff, rock outcrop or cave wall on one side of
    the upper-mid band ([|R - L| / (L + R) >= 0.25] when centre is not brighter
    than both sides). *)

val far_band_mad : Sv_readers.Gray_pgm.t -> Sv_readers.Gray_pgm.t -> float
(** Mean absolute pixel difference (0..255) between two equal-sized
    {!Sv_readers.Far_band} frames. Below 1.5 over 1 s indicates a visual stall
    against a wall or boulder, with zero false triggers on flat sunlit grass. *)
