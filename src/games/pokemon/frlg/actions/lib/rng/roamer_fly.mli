(** The roamer search's ({!Roamer_search}) Fly to Pallet Town, its cursor tapped
    from the cell the player flies from ({!Fly_towns.cursor_presses}) instead of
    homed to the fly map's corner, as the fork does on every Fly. *)

(** Where a travel's Fly starts. *)
type start =
  | From_vermilion  (** The ferry's arrival in Vermilion City: the first. *)
  | From_route1  (** Route 1's grass, near its south edge: every later one. *)

val route1_cell : Grid_geometry.Tile_pos.t
(** (4, 10): the lower of Route 1's two cells on Kanto's fly map, one above
    Pallet Town's (4, 11). *)

val plan : Fly_towns.t -> slot:int -> start -> (Fly.plan, string) result
(** The Fly to Pallet Town by the member in [slot], starting on [start]'s cell;
    an error names a town missing from the table. *)
