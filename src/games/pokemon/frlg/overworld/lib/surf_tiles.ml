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
let step_off_nudge_ms = 250
let max_nudges = 2

let wait_step_off () =
  ignore
    (Effects.await ~timeout_ms:step_off_ms (fun _ -> false) : Effects.awaited)

let still_surfing =
  Pokemon_engine.Failure.cause "still_surfing"
    "the leg off the water ended with the player still surfing"

let off_mount () =
  Effects.await ~timeout_ms:off_check_ms (fun m ->
      not (Frlg_readers.Surf_blob.surfing m))

let rec check_stepped_off ~nudge left =
  wait_step_off ();
  match Effects.with_probes Frlg_readers.Surf_blob.probes off_mount with
  | Holds _ -> Ok ()
  | Timeout -> (
      match nudge with
      | Some push when left > 0 ->
          push step_off_nudge_ms;
          check_stepped_off ~nudge (left - 1)
      | _ -> Error still_surfing)

let stepped_off ?nudge () = check_stepped_off ~nudge max_nudges
