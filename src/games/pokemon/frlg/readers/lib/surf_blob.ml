let probe_id = "surf.blob"

(* The player's lower half, GBA pixels x 113..127, y 82..92 of the 240 by 160
   picture: where Surf's mount shows under a surfing player. *)
let box : Wire.box = { x = 0.4708; y = 0.5125; w = 0.0583; h = 0.0625 }
let probes = [ Solid_color.probe ~id:probe_id box ]
let max_sum = 340.
let min_blue_over_red = -20.

let surfing m =
  Solid_color.holds m probe_id (fun s ->
      Solid_color.sum s.mean <= max_sum
      && s.mean.b -. s.mean.r >= min_blue_over_red)
