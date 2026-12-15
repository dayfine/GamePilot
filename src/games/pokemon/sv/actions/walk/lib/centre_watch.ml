type t = {
  max_ratio : float;
  mutable over_in_a_row : int;
  mutable tripped : Sv_readers.Minimap_corridor.t option;
}

let reads_to_trip = 2
let make ~max_ratio = { max_ratio; over_in_a_row = 0; tripped = None }

let observe t ~overworld reading =
  match (t.tripped, reading) with
  | Some _, _ | None, None -> ()
  | None, Some _ when not overworld -> ()
  | None, Some c ->
      if Float.abs (Sv_readers.Minimap_corridor.ratio c) > t.max_ratio then (
        t.over_in_a_row <- t.over_in_a_row + 1;
        if t.over_in_a_row >= reads_to_trip then t.tripped <- Some c)
      else t.over_in_a_row <- 0

let off_centre t = t.tripped

let message t (c : Sv_readers.Minimap_corridor.t) =
  Printf.sprintf
    "the player left the corridor's centre: offset %.1f px, half width %.1f px \
     (ratio %.2f, max %.2f) on %d reads in a row."
    c.offset_px c.half_width_px
    (Sv_readers.Minimap_corridor.ratio c)
    t.max_ratio reads_to_trip
