let probe_id = "surf.blob"

(* The player's lower half, GBA pixels x 113..127, y 82..92 of 240 by 160:
   where Surf's mount shows under a surfing player. *)
let box : Wire.box =
  { x = 113. /. 240.; y = 82. /. 160.; w = 14. /. 240.; h = 10. /. 160. }

let probes = [ Solid_color.probe ~id:probe_id box ]
let max_sum = 340.
let min_blue_over_red = 15.

let surfing m =
  Solid_color.holds m probe_id (fun s ->
      Solid_color.sum s.mean <= max_sum
      && s.mean.b -. s.mean.r >= min_blue_over_red)
