module PB = Switch.Picture_box
module CS = Switch.Color_share

let tl_id = "bdsp_mine_cnt_tl"
let ml_id = "bdsp_mine_cnt_ml"
let bl_id = "bdsp_mine_cnt_bl"
let br_id = "bdsp_mine_cnt_br"

(* Normalized digit bounding box measured on 640x360 Console A captures:
   x = 272..280 (0.4250..0.4375), y = 302..316 (0.8389..0.8778). *)
type digit_grid = { x : float; y : float; half_w : float; third_h : float }

let digit = { x = 0.4250; y = 0.8389; half_w = 0.00625; third_h = 0.0130 }

let tl_box : Wire.box =
  { x = digit.x; y = digit.y; w = digit.half_w; h = digit.third_h }

let ml_box : Wire.box =
  {
    x = digit.x;
    y = digit.y +. digit.third_h;
    w = digit.half_w;
    h = digit.third_h;
  }

let bl_box : Wire.box =
  {
    x = digit.x;
    y = digit.y +. (2. *. digit.third_h);
    w = digit.half_w;
    h = digit.third_h;
  }

let br_box : Wire.box =
  {
    x = digit.x +. digit.half_w;
    y = digit.y +. (2. *. digit.third_h);
    w = digit.half_w;
    h = digit.third_h;
  }

type ink_range = { min_ch : int; max_ch : int }

let ink = { min_ch = 0; max_ch = 130 }
let ink_min_rgb = (ink.min_ch, ink.min_ch, ink.min_ch)
let ink_max_rgb = (ink.max_ch, ink.max_ch, ink.max_ch)

type share_thresholds = {
  min_ink_sum : float;
  four_min_ml : float;
  four_max_tl : float;
  two_three_min_tl : float;
  three_min_br : float;
  two_min_bl_br_diff : float;
}

let thresholds =
  {
    min_ink_sum = 0.50;
    four_min_ml = 0.18;
    four_max_tl = 0.20;
    two_three_min_tl = 0.22;
    three_min_br = 0.25;
    two_min_bl_br_diff = 0.15;
  }

type item_counts = { two : int; three : int; four : int }

let counts = { two = 2; three = 3; four = 4 }

let count_probe ~picture ~id box =
  Option.map
    (fun b ->
      Wire.color_count_probe ~id ~box:b ~min:ink_min_rgb ~max:ink_max_rgb
        ~delivery:Every)
    (PB.clipped ~picture box)

let probes ~picture =
  List.filter_map Fun.id
    [
      count_probe ~picture ~id:tl_id tl_box;
      count_probe ~picture ~id:ml_id ml_box;
      count_probe ~picture ~id:bl_id bl_box;
      count_probe ~picture ~id:br_id br_box;
    ]

let classify_shares ~tl ~ml ~bl ~br =
  if tl +. ml +. bl +. br < thresholds.min_ink_sum then None
  else if ml >= thresholds.four_min_ml && tl <= thresholds.four_max_tl then
    Some counts.four
  else if
    tl >= thresholds.two_three_min_tl
    && br < thresholds.three_min_br
    && bl -. br >= thresholds.two_min_bl_br_diff
  then Some counts.two
  else if tl >= thresholds.two_three_min_tl && br >= thresholds.three_min_br
  then Some counts.three
  else None

let read m =
  match
    (CS.read m tl_id, CS.read m ml_id, CS.read m bl_id, CS.read m br_id)
  with
  | Some tl, Some ml, Some bl, Some br -> classify_shares ~tl ~ml ~bl ~br
  | _ -> None
