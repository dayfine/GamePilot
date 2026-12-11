let any_level = function 0 | 15 -> true | _ -> false

let blocks (map : Grid_maps.Map_data.t) ~from tile =
  match map.elevation with
  | None -> false
  | Some levels -> (
      match
        (Grid_maps.Grid.find levels from, Grid_maps.Grid.find levels tile)
      with
      | Some a, Some b -> a <> b && not (any_level a || any_level b)
      | _ -> false)

let step_blocked ~surfing map d into tile =
  let from = Grid_geometry.(Tile_pos.next into (Direction.opposite d)) in
  (not surfing) && blocks map ~from tile
