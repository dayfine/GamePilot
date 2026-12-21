module Cs = Sv_readers.Corridor_surface

(* A sector with >= 0.30 floor share is open; below 0.15 while another sector is
   open means a wall, rock or cliff drop borders that side. *)
let open_share = 0.30
let blocked_share = 0.15
let close_ahead_s = 0.9

let sector_of ~any_open share : Edge_sectors.sector =
  if any_open && share < blocked_share then
    { what = Edge_sectors.Wall; ahead = close_ahead_s }
  else { what = Edge_sectors.Open; ahead = Edge_sectors.reach }

let edge_sectors (r : Cs.reading) : Edge_sectors.t =
  let any_open =
    r.left >= open_share || r.centre >= open_share || r.right >= open_share
  in
  {
    left = sector_of ~any_open r.left;
    centre = sector_of ~any_open r.centre;
    right = sector_of ~any_open r.right;
  }

let rocks r = Edge_sectors.rocks (edge_sectors r)
