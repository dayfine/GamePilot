open Grid_maps
open Grid_geometry

let tile_at (map : Map_data.t) pos = Grid.find map.tiles pos

type landings = (string * Tile_pos.t) list

let landing_of maps (warp : Map_features.warp) =
  if not warp.one_way then None
  else
    Option.map
      (fun (p : Connected_maps.place) ->
        ((Connected_maps.map maps p.map).name, p.tile))
      (Connected_maps.warp_arrival maps warp)

let landings maps =
  List.init (Connected_maps.size maps) (Connected_maps.map maps)
  |> List.concat_map (fun (m : Map_data.t) ->
         List.filter_map (landing_of maps) m.warps)

(* A landing (found from the one-way warps onto it) is plain floor: pokefirered
   runs a warp event only on a warp tile ([MetatileBehavior_IsWarpDoor]). *)
let warp_at landings (map : Map_data.t) pos =
  let landing (name, tile) = name = map.name && Tile_pos.equal tile pos in
  if List.exists landing landings then None else Map_data.warp_at map pos

let exit_mat landings map here d =
  match warp_at landings map here with
  | Some ({ enter = Walk way; _ } as warp) when way = d -> Some warp
  | _ -> None

let door_ahead landings map ahead (d : Direction.t) =
  if d <> North then None
  else
    match (warp_at landings map ahead, tile_at map ahead) with
    | Some ({ enter = Walk_into; _ } as warp), _ -> Some warp
    | Some warp, Some Door -> Some warp
    | _ -> None

let warps_on_step (warp : Map_features.warp) =
  match warp.enter with Step_on | Cave_entrance -> true | _ -> false

let hole_at landings map pos =
  tile_at map pos = Some Tile_kind.Fall_hole
  ||
  match warp_at landings map pos with
  | Some { one_way; _ } -> one_way
  | None -> false

let off_maps landings maps map here d =
  let ahead = Tile_pos.next here d in
  let warp =
    match (exit_mat landings map here d, door_ahead landings map ahead d) with
    | Some warp, _ | None, Some warp -> Some warp
    | None, None -> (
        match warp_at landings map ahead with
        | Some warp when warps_on_step warp -> Some warp
        | _ -> None)
  in
  match warp with
  | Some warp -> Option.is_none (Connected_maps.warp_arrival maps warp)
  | None -> false

let walks_out landings map pos =
  match (warp_at landings map pos, tile_at map pos) with
  | Some { enter = Walk_into | Cave_entrance; _ }, _ | _, Some Door -> true
  | _ -> false
