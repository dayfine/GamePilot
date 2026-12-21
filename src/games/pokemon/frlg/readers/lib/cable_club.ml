(* Boxes are fractions of the game picture (the Switch's nso-gba viewport). *)

type screen = Desk_menu | Group_menu | Link_screen | Other

let desk_box_id = "cable_club.desk_box"
let group_box_id = "cable_club.group_box"
let top_bar_id = "cable_club.top_bar"

let boxes : (string * Wire.box) list =
  [
    (desk_box_id, { x = 0.365; y = 0.053; w = 0.035; h = 0.029 });
    (group_box_id, { x = 0.827; y = 0.356; w = 0.019; h = 0.029 });
    (top_bar_id, { x = 0.4615; y = 0.004; w = 0.038; h = 0.026 });
  ]

let probes = List.map (fun (id, b) -> Solid_color.probe ~id b) boxes
let white_min = 215.
let white_max_tint = 15.

let is_white (s : Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  Float.min r (Float.min g b) >= white_min
  && Float.abs (r -. b) <= white_max_tint
  && Float.abs (g -. b) <= white_max_tint

(* The wireless screens' top bar: a flat grey, about (104, 104, 104) with no
   spread; the save screens' dark bar there has a wide one. *)
let grey_min = 70.
let grey_max = 140.
let grey_max_tint = 30.
let grey_max_stddev_sum = 30.

let is_grey (s : Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  Float.min r (Float.min g b) >= grey_min
  && Float.max r (Float.max g b) <= grey_max
  && Float.abs (r -. b) <= grey_max_tint
  && Float.abs (g -. b) <= grey_max_tint
  && Solid_color.sum s.stddev <= grey_max_stddev_sum

let classify m =
  if Solid_color.holds m top_bar_id is_grey then Link_screen
  else if Solid_color.holds m group_box_id is_white then Group_menu
  else if Solid_color.holds m desk_box_id is_white then Desk_menu
  else Other
