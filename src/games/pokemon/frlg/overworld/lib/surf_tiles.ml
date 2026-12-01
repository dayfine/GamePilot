open Grid_maps

let on_water (map : Map_data.t) pos = Grid.find map.tiles pos = Some Water

(* CanStopSurfing's MapGridGetElevationAt(x, y) == 3. *)
let shore_elevation = 3

let steps_off_onto (map : Map_data.t) pos =
  match map.elevation with
  | Some levels -> Grid.find levels pos = Some shore_elevation
  | None -> true

let enters ~surfing map pos ~on_foot =
  if surfing then on_water map pos || (on_foot && steps_off_onto map pos)
  else on_foot

(* As Surf_off's step off the water (step_off_wait_ms). *)
let step_off_ms = 1000

let wait_step_off () =
  ignore
    (Effects.await ~timeout_ms:step_off_ms (fun _ -> false) : Effects.awaited)
