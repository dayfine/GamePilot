open Grid_maps
open Grid_geometry

let tile_at (map : Map_data.t) pos = Grid.find map.tiles pos

let into_hole maps warp =
  match Connected_maps.warp_arrival maps warp with
  | Some arrival -> (
      let map = Connected_maps.map maps arrival.map in
      match Map_data.warp_at map arrival.tile with
      | Some { one_way; _ } -> one_way
      | None -> false)
  | None -> false

let warp_at maps map pos =
  match Map_data.warp_at map pos with
  | Some warp when into_hole maps warp -> None
  | found -> found

let exit_mat maps map here d =
  match warp_at maps map here with
  | Some ({ enter = Walk way; _ } as warp) when way = d -> Some warp
  | _ -> None

let door_ahead maps map ahead (d : Direction.t) =
  if d <> North then None
  else
    match (warp_at maps map ahead, tile_at map ahead) with
    | Some ({ enter = Walk_into; _ } as warp), _ -> Some warp
    | Some warp, Some Door -> Some warp
    | _ -> None

let warps_on_step (warp : Map_features.warp) =
  match warp.enter with Step_on | Cave_entrance -> true | _ -> false

let walks_out maps map pos =
  match (warp_at maps map pos, tile_at map pos) with
  | Some { enter = Walk_into | Cave_entrance; _ }, _ | _, Some Door -> true
  | _ -> false
