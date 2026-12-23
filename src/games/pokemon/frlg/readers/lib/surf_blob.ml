let probe_id = "surf.blob"

(* The player's lower half, GBA pixels x 113..127, y 82..92 of the 240 by 160
   picture: where Surf's mount shows under a surfing player. *)
let box : Wire.box = { x = 0.4708; y = 0.5125; w = 0.0583; h = 0.0625 }
let legs_probe_id = "surf.legs"

(* A band across the player's legs, GBA pixels x 113..127, y 83..86: the
   mount's darkest rows. *)
let legs_box : Wire.box = { x = 0.4708; y = 0.5188; w = 0.0583; h = 0.025 }

let probes =
  [
    Solid_color.probe ~id:probe_id box;
    Solid_color.probe ~id:legs_probe_id legs_box;
  ]

let max_sum = 340.
let min_blue_over_red = -20.
let min_blue_over_green = 0.
let max_legs_sum = 290.

let surfing m =
  Solid_color.holds m probe_id (fun s ->
      Solid_color.sum s.mean <= max_sum
      && s.mean.b -. s.mean.r >= min_blue_over_red
      && s.mean.b -. s.mean.g >= min_blue_over_green)
  && Solid_color.holds m legs_probe_id (fun s ->
         Solid_color.sum s.mean <= max_legs_sum)
