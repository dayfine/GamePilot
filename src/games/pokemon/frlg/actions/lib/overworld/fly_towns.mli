(** Fly's destinations: each town's region map, cell on it and landing tile,
    read from [src/games/pokemon/frlg/assets/fly_towns.json] (made from
    pokefirered, as its ["source"] says). The fly map shows only the player's
    region (Kanto, Sevii 1-3, 4-5 or 6-7) with no switch, so a town is reached
    from its own region only. The fork (Overworld/PokemonFRLG_FlyMap.cpp) has
    Kanto's towns; the Sevii regions are ours. *)

type town = {
  name : string;  (** The map's name, as a plan names it (["CeladonCity"]). *)
  region : string;
      (** Its region map: ["kanto"], ["sevii_123"], ["sevii_45"] or
          ["sevii_67"]. *)
  cell : Grid_geometry.Tile_pos.t;
      (** Presses right and down from the map's top-left corner. *)
  landing : Pokemon_engine.Pose.observed;
      (** Facing south, as every Fly lands the player; a walk from it needs no
          turn tap first, which would be a step when the player already faces
          the leg's way. *)
}

type t = {
  columns : int;  (** Cells across each region's fly map. *)
  rows : int;  (** Cells down. *)
  towns : town list;  (** Every region's, Kanto's first, Pallet Town first. *)
}

val asset : string
(** The table's path from the repo root. *)

val parse : Yojson.Safe.t -> (t, string) result

val load : unit -> (t, string) result
(** The table, found from the working directory ({!Repo_io.Repo_files.locate})
    and read once. *)

val find : t -> string -> town option

val same_region : town -> town -> bool
(** Whether a Fly from one town can reach the other: one region map. *)

val cursor_presses : ?from:Grid_geometry.Tile_pos.t -> town -> Wire.command list
(** On the fly map: up-left held to the corner, then taps to the town's cell.
    The cursor starts on the player's cell and stops at the map's edge
    (pokefirered src/region_map.c, CreateMapCursor, HandleRegionMapInput). With
    [from], the cell it starts on when the caller knows it, only those taps. *)
