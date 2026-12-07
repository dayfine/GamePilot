module PB = Switch.Picture_box
module SC = Switch.Solid_color

type screen = Action_menu | Forced_switch | Dialog | Black | Other

type hp_bar_layout = {
  prefix : string;
  x : float;
  y : float;
  w : float;
  h : float;
  segments : int;
}

type hp_thresholds = {
  min_chroma : float;
  min_brightness : float;
  max_stddev_sum : float;
}

type color_target = {
  id : string;
  box : Wire.box;
  r_share : float;
  g_share : float;
  b_share : float;
  max_dist : float;
  min_rgb_sum : float;
  max_rgb_sum : float;
}

let foe_bar : hp_bar_layout =
  {
    prefix = "bdsp_foe_hp_";
    x = 0.767;
    y = 0.115;
    w = 0.199;
    h = 0.013;
    segments = 10;
  }

let player_bar : hp_bar_layout =
  {
    prefix = "bdsp_ply_hp_";
    x = 0.046;
    y = 0.882;
    w = 0.199;
    h = 0.013;
    segments = 10;
  }

let hp_thresh : hp_thresholds =
  { min_chroma = 35.; min_brightness = 90.; max_stddev_sum = 140. }

let sleep_badge : color_target =
  {
    id = "bdsp_foe_slp";
    box = { x = 0.889; y = 0.063; w = 0.090; h = 0.043 };
    r_share = 0.232;
    g_share = 0.334;
    b_share = 0.433;
    max_dist = 0.09;
    min_rgb_sum = 380.;
    max_rgb_sum = 620.;
  }

(* The Paralysis pill sits where the Sleep pill does, in place of the foe's
   level (BDSP cross-fades the level and the pill). Its colour comes from the
   badge art (Bulbapedia's ParalysisIC_BDSP.png, a yellow pill) shifted as the
   capture card shifts the Sleep pill's art (red and green about 8% up, blue
   clipped): the fixture test/images/status/foe-par-latios.png is a real Sleep
   pill recoloured so (dev/reader_fixtures/bdsp_status_badge.py).

   Headroom, as share distance, shifts included: the drawn pill 0.031 or less,
   the Sleep pill and the healthy plate 0.316 or more; the art's own deeper
   yellow would read about 0.09. 0.15 holds both and stays under half the
   nearest other.
   TODO(test): a console capture of a paralysed foe, since the pill here is
   drawn. *)
let paralysis_badge : color_target =
  {
    id = "bdsp_foe_par";
    box = sleep_badge.box;
    r_share = 0.498;
    g_share = 0.436;
    b_share = 0.066;
    max_dist = 0.15;
    min_rgb_sum = 300.;
    max_rgb_sum = 620.;
  }

let fswitch_top_id = "bdsp_fswitch_top"
let fswitch_bot_id = "bdsp_fswitch_bot"
let fswitch_left_id = "bdsp_fswitch_l"
let fswitch_top_border_id = "bdsp_fswitch_tb"
let fswitch_border_min_stddev_sum = 30.

(* Wild-battle post-faint Yes/No prompt ("Use next Pokémon" / "Run"):
   white interior margins plus left and top border contrast. Uses left/top
   anchors so box width differences across game languages do not break it. *)
let fswitch_boxes : (string * Wire.box) list =
  [
    (fswitch_top_id, { x = 0.300; y = 0.728; w = 0.160; h = 0.015 });
    (fswitch_bot_id, { x = 0.300; y = 0.855; w = 0.160; h = 0.014 });
    (fswitch_left_id, { x = 0.272; y = 0.740; w = 0.018; h = 0.110 });
    (fswitch_top_border_id, { x = 0.300; y = 0.714; w = 0.160; h = 0.016 });
  ]

let seg_id bar idx = Printf.sprintf "%s%d" bar.prefix idx

let color_probe ~picture ~id box =
  Option.map
    (fun box -> Wire.color_stats_probe ~id ~box ~delivery:Every)
    (PB.clipped ~picture box)

let segment_probe ~picture bar seg_w idx =
  let box : Wire.box =
    {
      x = bar.x +. (float_of_int idx *. seg_w);
      y = bar.y;
      w = seg_w;
      h = bar.h;
    }
  in
  color_probe ~picture ~id:(seg_id bar idx) box

let bar_probes ~picture bar =
  let seg_w = bar.w /. float_of_int bar.segments in
  List.init bar.segments (segment_probe ~picture bar seg_w)
  |> List.filter_map Fun.id

let probes ~picture =
  let fswitch_probes =
    List.filter_map
      (fun (id, box) -> color_probe ~picture ~id box)
      fswitch_boxes
  in
  let badges =
    List.filter_map
      (fun (t : color_target) -> color_probe ~picture ~id:t.id t.box)
      [ sleep_badge; paralysis_badge ]
  in
  bar_probes ~picture foe_bar
  @ bar_probes ~picture player_bar
  @ badges @ fswitch_probes

let action_rows = [ 0; 1; 2; 3 ]
let cursor_top = 0.575
let cursor_row_height = 0.109
let cursor_corner_height = 0.022
let cursor_left_x = 0.789
let cursor_left_width = 0.017
let cursor_right_x = 0.981
let cursor_right_width = 0.013

(* The cursor's bracket corners are red to orange L shapes in a white outline,
   from (255, 74, 55) at the top to (255, 143, 51) at the foot. Counting white
   would not tell the bracket from a cloudy sky behind an unlit row's corners.
   The test counts the bracket's orange: red over blue and over green, and green over blue,
   which no white, grey or sky passes, and which keeps out the Fight button's
   red (green about blue) and the Bag button's yellow (red near green).

   Headroom, as a share of a corner box, shifts included: lit 0.092 or more,
   unlit 0.000. Green over blue is the tight one: at 30 a reddish Pokémon
   behind a row reaches 0.056, at 45 lit corners fall to 0.082.
   The share needed, 0.04, is under half the least lit one. *)
let bracket_orange : Wire.Line_shares.test =
  [
    { weights = (1, 0, -1); op = Greater; value = 150 };
    { weights = (0, 1, -1); op = Greater; value = 40 };
    { weights = (1, -1, 0); op = Greater; value = 70 };
  ]

let cursor_min_share = 0.04

let cursor_sides =
  [
    ("l", cursor_left_x, cursor_left_width);
    ("r", cursor_right_x, cursor_right_width);
  ]

let cursor_id row side = Printf.sprintf "bdsp_battle_cursor_%d_%s" row side

let cursor_probe ~picture row (side, x, w) =
  let box : Wire.box =
    {
      x;
      y = cursor_top +. (float_of_int row *. cursor_row_height);
      w;
      h = cursor_corner_height;
    }
  in
  Option.bind (PB.clipped ~picture box) (fun box ->
      Result.to_option
        (Wire.line_shares_probe ~id:(cursor_id row side) ~box ~delivery:Every
           ~test:bracket_orange))

let cursor_probes ~picture =
  List.concat_map
    (fun row -> List.filter_map (cursor_probe ~picture row) cursor_sides)
    action_rows

(* A white [core.color_count@1] result under the same id, as wire logs from
   before the orange test hold, is no reading. *)
let has_cursor_corner m row (side, _, _) =
  match Effects.probe m (cursor_id row side) with
  | Some (Wire.Line_shares { rows; _ }) when rows <> [] ->
      List.fold_left ( +. ) 0. rows /. float_of_int (List.length rows)
      >= cursor_min_share
  | _ -> false

(* NOTE: both corners must be lit. While the menu slides in, the right
   corners show before the left ones (a white count read up to 0.137 on row 0
   with the left ones at 0). *)
let action_menu_row m =
  if not (Battle_detector.shown m) then None
  else
    let highlighted row = List.for_all (has_cursor_corner m row) cursor_sides in
    match List.filter highlighted action_rows with
    | [ row ] -> Some row
    | _ -> None

let all_battle_probes ~picture =
  probes ~picture @ cursor_probes ~picture
  @ Battle_detector.probes ~picture
  @ Dialog_detector.probes ~picture
  @ Switch.Black_screen.probes ~picture

let is_filled_hp_segment (s : SC.stats) =
  let max_c = Float.max s.mean.r (Float.max s.mean.g s.mean.b) in
  let min_c = Float.min s.mean.r (Float.min s.mean.g s.mean.b) in
  let chroma = max_c -. min_c in
  chroma >= hp_thresh.min_chroma
  && max_c >= hp_thresh.min_brightness
  && SC.sum s.stddev <= hp_thresh.max_stddev_sum

let read_hp_bar m bar =
  let rec loop idx seen filled =
    if idx >= bar.segments then
      if seen = 0 then None
      else Some (float_of_int filled /. float_of_int bar.segments)
    else
      match SC.stats m (seg_id bar idx) with
      | None -> loop (idx + 1) seen filled
      | Some s ->
          let filled = if is_filled_hp_segment s then filled + 1 else filled in
          loop (idx + 1) (seen + 1) filled
  in
  loop 0 0 0

let foe_hp_ratio m = read_hp_bar m foe_bar
let player_hp_ratio m = read_hp_bar m player_bar

let matches_target_opt m (t : color_target) =
  match SC.stats m t.id with
  | None -> None
  | Some s ->
      let avg_sum = SC.sum s.mean in
      if avg_sum < t.min_rgb_sum || avg_sum > t.max_rgb_sum then Some false
      else
        let dr = (s.mean.r /. avg_sum) -. t.r_share in
        let dg = (s.mean.g /. avg_sum) -. t.g_share in
        let db = (s.mean.b /. avg_sum) -. t.b_share in
        Some (sqrt ((dr *. dr) +. (dg *. dg) +. (db *. db)) <= t.max_dist)

let foe_asleep m = matches_target_opt m sleep_badge
let foe_paralyzed m = matches_target_opt m paralysis_badge

let is_white m id =
  match SC.stats m id with Some s -> SC.is_white s | None -> false

let border_ok m id =
  match SC.stats m id with
  | Some s -> SC.sum s.stddev >= fswitch_border_min_stddev_sum
  | None -> false

let forced_switch_shown m =
  is_white m fswitch_top_id && is_white m fswitch_bot_id
  && border_ok m fswitch_left_id
  && border_ok m fswitch_top_border_id

let classify_screen m =
  if Battle_detector.shown m then Action_menu
  else if forced_switch_shown m then Forced_switch
  else if Dialog_detector.shown m then Dialog
  else if Switch.Black_screen.shown m then Black
  else Other
