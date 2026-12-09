open Grid_maps
open Grid_geometry

let maps_dir = "third_party/PokemonSimulation/data/games/bdsp/maps"
let world_name = "sinnoh"

(* The decomp's world cells (pret/pokediamond): the fork's Route 201 at
   (96, 839), Sandgem at (160, 832), Route 202 at (159, 800); Twinleaf's coord
   events sit at world (108, 867) and (105, 876), the Lakefront's at (80, 844). *)
let placements =
  [
    ("TwinleafTown", { Tile_pos.x = 96; y = 864 });
    ("Route201", { x = 96; y = 839 });
    ("VerityLakefront", { x = 64; y = 832 });
    ("SandgemTown", { x = 160; y = 832 });
    ("Route202", { x = 159; y = 800 });
  ]

let placed (map : Map_data.t) =
  match List.assoc_opt map.name placements with
  | Some offset -> { map with world = Some { world_name; offset } }
  | None -> map

let of_maps maps =
  Connected_maps.create (Connected_maps.connect_by_world (List.map placed maps))

let load_all dir =
  let add acc name =
    Result.bind acc (fun maps ->
        Result.map
          (fun m -> m :: maps)
          (Map_file.load_runtime ~maps_dir:dir name))
  in
  Result.map List.rev
    (List.fold_left add (Ok []) (Map_file.runtime_names ~maps_dir:dir))

let load () =
  Result.bind (Repo_io.Repo_files.require maps_dir) (fun dir ->
      Result.map of_maps (load_all dir))
