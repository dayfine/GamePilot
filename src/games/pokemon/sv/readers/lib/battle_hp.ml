let probe_id = "sv.battle_hp_left"

let left_tip_box =
  Switch.Native_box.of_fractions
    { left = 0.052; top = 0.880; width = 0.016; height = 0.020 }

let green_g_min = 140.
let green_g_over_r_min = 60.
let probes ~picture = Switch.Box_color.probe ~picture ~id:probe_id left_tip_box

(* The whole bar on the action menu's card, inside its outline: the lit part
   from its left end is the HP left (38/132, 54/132 and 114/132 read 0.289,
   0.411 and 0.854). *)
let bar : Switch.Native_box.t = { x = 100; y = 952; w = 270; h = 22 }
let green_id = "sv.battle_hp_bar_green"
let warm_id = "sv.battle_hp_bar_warm"

(* Green over half; yellow-orange to red below: red high, blue low. *)
let channel_max = 255
let green_min_g = 150
let green_max_rb = 130
let warm_min_r = 180
let warm_max_b = 110

let green : Wire.color_range =
  { min = (0, green_min_g, 0); max = (green_max_rb, channel_max, green_max_rb) }

let warm : Wire.color_range =
  { min = (warm_min_r, 0, 0); max = (channel_max, channel_max, warm_max_b) }

let bar_probes ~picture =
  match Switch.Native_box.probe_box ~picture bar with
  | None -> []
  | Some box ->
      List.map
        (fun (id, (c : Wire.color_range)) ->
          Wire.color_count_probe ~id ~box ~delivery:Every ~min:c.min ~max:c.max)
        [ (green_id, green); (warm_id, warm) ]

let fraction m =
  match
    (Switch.Color_share.read m green_id, Switch.Color_share.read m warm_id)
  with
  | Some g, Some w -> Some (Float.min 1. (g +. w))
  | _ -> None

let is_green (c : Wire.rgb) =
  c.g -. c.r >= green_g_over_r_min && c.g >= green_g_min

let is_low (frame : Wire.frame) =
  match Switch.Box_color.read frame probe_id with
  | None -> false
  | Some stats -> not (is_green stats.mean)
