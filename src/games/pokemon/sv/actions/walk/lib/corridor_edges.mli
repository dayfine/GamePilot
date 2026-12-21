(** Converts a live {!Sv_readers.Corridor_surface.reading} into walking-view
    {!Edge_sectors.t} obstacles for {!Pokemon_dodge}, so a corridor walk steers
    away from walls, boulders and cliff edges where the walkable surface drops
    out. GamePilot's own. *)

val edge_sectors : Sv_readers.Corridor_surface.reading -> Edge_sectors.t
(** Maps each sector's floor coverage into {!Edge_sectors.what}: when a side
    sector falls below the walkable floor threshold while another sector is
    open, marks that side as a close {!Edge_sectors.Wall} so dodging steers
    toward the open side. *)

val rocks : Sv_readers.Corridor_surface.reading -> Overworld_camera.pokemon list
(** {!edge_sectors} converted to obstacle points via {!Edge_sectors.rocks}. *)
