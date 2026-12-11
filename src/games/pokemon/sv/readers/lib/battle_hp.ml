let probe_id = "sv.battle_hp_left"

let left_tip_box =
  Switch.Native_box.of_fractions
    { left = 0.052; top = 0.880; width = 0.016; height = 0.020 }

let green_g_min = 140.
let green_g_over_r_min = 60.
let probes ~picture = Switch.Box_color.probe ~picture ~id:probe_id left_tip_box

(* The bar on the action menu's card, inside its outline (1080p x 100 to 379,
   y 946 to 981), its top three rows only: the white HP digits ("136/136")
   cover its right half from y 950 or 951 to 976, and a box through them read
   a full bar as 0.84. Above them the lit share is the HP left over the bar's
   whole length (images/battle-hp: 9/38 to 136/136 within 0.003). *)
let bar : Switch.Native_box.t = { x = 100; y = 947; w = 280; h = 3 }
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

(* A double's right card (the partner's) is the left card moved 330 px right:
   its bar runs 1080p x 430 to 709 at the same height (on 640-wide frames of
   a double, the bars span x 35 to 127 and 144 to 236). *)
let partner_bar : Switch.Native_box.t = { bar with x = 430 }
let partner_green_id = "sv.battle_hp_partner_bar_green"
let partner_warm_id = "sv.battle_hp_partner_bar_warm"

let probes_over ~picture box ~green_id ~warm_id =
  match Switch.Native_box.probe_box ~picture box with
  | None -> []
  | Some box ->
      List.map
        (fun (id, (c : Wire.color_range)) ->
          Wire.color_count_probe ~id ~box ~delivery:Every ~min:c.min ~max:c.max)
        [ (green_id, green); (warm_id, warm) ]

let bar_probes ~picture = probes_over ~picture bar ~green_id ~warm_id

let partner_bar_probes ~picture =
  probes_over ~picture partner_bar ~green_id:partner_green_id
    ~warm_id:partner_warm_id

let lit_share m ~green_id ~warm_id =
  match
    (Switch.Color_share.read m green_id, Switch.Color_share.read m warm_id)
  with
  | Some g, Some w -> Some (Float.min 1. (g +. w))
  | _ -> None

let fraction m = lit_share m ~green_id ~warm_id

let partner_fraction m =
  lit_share m ~green_id:partner_green_id ~warm_id:partner_warm_id

let is_green (c : Wire.rgb) =
  c.g -. c.r >= green_g_over_r_min && c.g >= green_g_min

let is_low (frame : Wire.frame) =
  match Switch.Box_color.read frame probe_id with
  | None -> false
  | Some stats -> not (is_green stats.mean)
