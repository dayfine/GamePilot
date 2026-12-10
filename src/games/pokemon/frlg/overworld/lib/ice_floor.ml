let rec slide_end ~on_ice ~ahead p =
  if not (on_ice p) then p
  else
    match ahead p with Some next -> slide_end ~on_ice ~ahead next | None -> p

(* A walking tile takes two of a run's (16 frames and 8). *)
let run_tiles_per_walk_tile = 2

let press_time ~running tiles =
  if running || tiles <= 1 then tiles
  else 1 + ((tiles - 1 + run_tiles_per_walk_tile - 1) / run_tiles_per_walk_tile)
