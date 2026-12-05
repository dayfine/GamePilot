type t = Paldea | Kitakami | Blueberry

let left : Switch.Native_box.t = { x = 660; y = 410; w = 60; h = 40 }
let right : Switch.Native_box.t = { x = 1140; y = 410; w = 60; h = 40 }
let left_id = "sv.map_region_left"
let right_id = "sv.map_region_right"

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:left_id left
  @ Switch.Box_color.probe ~picture ~id:right_id right

type crater = {
  mean_lo : float;
  mean_hi : float;
  max_spread : float;
  max_stddev_sum : float;
}

let crater =
  { mean_lo = 70.; mean_hi = 150.; max_spread = 45.; max_stddev_sum = 45. }

let pool_min = 140.

type teal = { red_hi : float; blue_over_red : float }

let teal = { red_hi = 120.; blue_over_red = 50. }
let channels (c : Wire.rgb) = [ c.r; c.g; c.b ]
let lowest c = List.fold_left Float.min Float.infinity (channels c)
let highest c = List.fold_left Float.max Float.neg_infinity (channels c)

let is_crater (s : Switch.Solid_color.stats) =
  lowest s.mean >= crater.mean_lo
  && highest s.mean <= crater.mean_hi
  && highest s.mean -. lowest s.mean <= crater.max_spread
  && Switch.Solid_color.sum s.stddev <= crater.max_stddev_sum

let is_pool (s : Switch.Solid_color.stats) = lowest s.mean >= pool_min

let is_teal (s : Switch.Solid_color.stats) =
  s.mean.r <= teal.red_hi && s.mean.b -. s.mean.r >= teal.blue_over_red

let region_of s =
  if is_crater s then Some Paldea
  else if is_pool s then Some Kitakami
  else if is_teal s then Some Blueberry
  else None

let read m =
  let patch id = Option.bind (Switch.Solid_color.stats m id) region_of in
  match (patch left_id, patch right_id) with
  | Some a, Some b when a = b -> Some a
  | _ -> None
