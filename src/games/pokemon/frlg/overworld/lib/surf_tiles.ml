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

let step_off_ms = 1000
let off_check_ms = 500

let wait_step_off () =
  ignore
    (Effects.await ~timeout_ms:step_off_ms (fun _ -> false) : Effects.awaited)

let stepped_off () =
  wait_step_off ();
  Effects.with_probes Frlg_readers.Surf_blob.probes (fun () ->
      match
        Effects.await ~timeout_ms:off_check_ms (fun m ->
            not (Frlg_readers.Surf_blob.surfing m))
      with
      | Holds _ -> Ok ()
      | Timeout ->
          Error
            (Pokemon_engine.Failure.cause "still_surfing"
               "the leg off the water ended with the player still surfing"))
