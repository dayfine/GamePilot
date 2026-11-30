module PB = Switch.Picture_box
module SC = Switch.Solid_color

let left_id = "bdsp_receive_left"
let right_id = "bdsp_receive_right"

(* The fork's two boxes, down the left and the right. *)
let boxes : (string * Wire.box) list =
  [
    (left_id, { x = 0.05; y = 0.10; w = 0.10; h = 0.80 });
    (right_id, { x = 0.87; y = 0.10; w = 0.10; h = 0.80 });
  ]

(* The fork's expected colour ratio, its minimum channel sum and its stddev
   limit; the share distance is ours (see the .mli). *)
let blue_shares : Wire.rgb = { r = 0.22951; g = 0.340853; b = 0.429638 }
let min_rgb_sum = 100.
let max_stddev_sum = 20.
let max_share_distance = 0.10

let probes ~picture =
  List.filter_map
    (fun (id, box) ->
      Option.map
        (fun b -> Wire.color_stats_probe ~id ~box:b ~delivery:Every)
        (PB.clipped ~picture box))
    boxes

let is_background m id =
  match SC.stats m id with
  | None -> false
  | Some s ->
      let sum = SC.sum s.mean in
      sum >= min_rgb_sum
      && SC.sum s.stddev <= max_stddev_sum
      && SC.distance
           { r = s.mean.r /. sum; g = s.mean.g /. sum; b = s.mean.b /. sum }
           blue_shares
         <= max_share_distance

let shown m = is_background m left_id && is_background m right_id
