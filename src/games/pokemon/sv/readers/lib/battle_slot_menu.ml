type layout = {
  id_prefix : string;
  slot_count : int;
  box_x : int;
  box_w : int;
  box_h : int;
  row_top_0 : int;
  row_pitch : int;
  navy_stddev_max : float;
  min_navy : int;
  require_all_rows : bool;
  require_slot_0 : bool;
  dark_even_rows : bool;
}

let id_of layout slot = Printf.sprintf "%s.%d" layout.id_prefix slot

let slot_box layout slot : Switch.Native_box.t =
  {
    x = layout.box_x;
    y = layout.row_top_0 + (slot * layout.row_pitch);
    w = layout.box_w;
    h = layout.box_h;
  }

let probes layout ~picture =
  List.init layout.slot_count (fun slot ->
      Switch.Box_color.probe ~picture ~id:(id_of layout slot)
        (slot_box layout slot))
  |> List.concat

let yellow_r_min = 200.
let yellow_g_min = 165.
let yellow_b_max = 60.

let is_selected (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow_r_min && s.mean.g >= yellow_g_min
  && s.mean.b <= yellow_b_max

let navy_r_max = 75.
let navy_g_max = 95.
let navy_b_min = 50.
let navy_b_max = 120.

(* The rows are translucent: over the bright Blueberry battle court (a double
   battle, console A, 2026-12-05) they read anywhere from (44, 80, 104) to
   (114, 133, 143) as the menu fades in and the camera moves, too bright for
   the dark navy range. What stays is the order of the channels: plainly blue,
   blue over green over red. The grey-red floor behind Katy's Gym battle
   ((82, 61, 63), (76, 68, 77)) stays out. Over the Asado Desert's sand
   (02.29's verification, 2026-12-06, Scarlet, a wild Rufflet) the rows read
   (78, 86, 94) to (77, 85, 92): warmer, the margins narrower (blue over red by
   16, green over red by 8), the order the same. *)
let lit_r_max = 140.
let lit_b_max = 200.
let lit_b_over_r = 12.
let lit_g_over_r = 5.
let lit_b_over_g = 5.

let is_navy (c : Wire.rgb) =
  c.r <= navy_r_max && c.g <= navy_g_max && c.b >= navy_b_min
  && c.b <= navy_b_max

let is_lit_navy (c : Wire.rgb) =
  c.r <= lit_r_max && c.b <= lit_b_max
  && c.b -. c.r >= lit_b_over_r
  && c.g -. c.r >= lit_g_over_r
  && c.b -. c.g >= lit_b_over_g

(* Over orange sand the translucent rows lose their blue: they read grey,
   (78, 80, 82) to (76, 68, 69), even or a little red, so no channel order
   holds. What stays is a dark, even patch: channels at most 90 and within
   about 11 of each other, the stddevs summing to about 9. A grey-red gym
   floor ((82, 61, 63), (76, 68, 77)) is as dark and as neutral but textured,
   its stddevs summing to 21.5 or more, so the stddev keeps it out where the
   hue cannot. *)
type dark_limits = {
  channel_max : float;
  spread_max : float;
  stddev_max : float;
}

let dark = { channel_max = 125.; spread_max = 32.; stddev_max = 15. }

let is_dark_even (s : Switch.Solid_color.stats) =
  let hi = Float.max s.mean.r (Float.max s.mean.g s.mean.b)
  and lo = Float.min s.mean.r (Float.min s.mean.g s.mean.b) in
  hi <= dark.channel_max
  && hi -. lo <= dark.spread_max
  && Switch.Solid_color.sum s.stddev <= dark.stddev_max

let is_navy_row layout (s : Switch.Solid_color.stats) =
  (is_navy s.mean || is_lit_navy s.mean)
  && Switch.Solid_color.sum s.stddev <= layout.navy_stddev_max

let is_unselected layout s =
  is_navy_row layout s || (layout.dark_even_rows && is_dark_even s)

(* As a menu fades in or flashes out over a grey-red gym floor, its rows are
   dark and even too, but tinted: green under red and blue, red plus blue
   minus twice green 16 or more, where the sand's rows reach 9. The selected
   row then is not yet (or no longer) a steady yellow: it is mid-fade (its
   stddevs summing to 31 or more against about 24) or flashing white (blue 46
   or more against under 10). A menu read by dark rows is refused when both
   hold; either alone keeps the read, so a colour shift of the capture moving
   one of them does not lose the menu. *)
type fade_limits = {
  steady_b_max : float;
  steady_stddev_max : float;
  tint_max : float;
}

let fade = { steady_b_max = 30.; steady_stddev_max = 29.5; tint_max = 13. }

let is_steady (s : Switch.Solid_color.stats) =
  s.mean.b <= fade.steady_b_max
  && Switch.Solid_color.sum s.stddev <= fade.steady_stddev_max

let is_tinted_dark_row layout = function
  | Some (s : Switch.Solid_color.stats) ->
      (not (is_selected s))
      && (not (is_navy_row layout s))
      && s.mean.r +. s.mean.b -. (2. *. s.mean.g) > fade.tint_max
  | None -> false

let is_fading_over_floor layout slots slot =
  match slots.(slot) with
  | Some s ->
      layout.dark_even_rows
      && (not (is_steady s))
      && Array.exists (is_tinted_dark_row layout) slots
  | None -> false

let is_row layout = function
  | Some s -> is_selected s || is_unselected layout s
  | None -> false

let scan layout slots =
  let rec go idx selected navy =
    if idx >= layout.slot_count then
      if navy >= layout.min_navy then selected else None
    else
      match slots.(idx) with
      | Some s when is_selected s -> (
          match selected with
          | None -> go (idx + 1) (Some idx) navy
          | Some _ -> None)
      | Some s when is_unselected layout s -> go (idx + 1) selected (navy + 1)
      | _ when layout.require_all_rows -> None
      | _ -> go (idx + 1) selected navy
  in
  go 0 None 0

let read layout m =
  let slots =
    Array.init layout.slot_count (fun slot ->
        Switch.Solid_color.stats m (id_of layout slot))
  in
  if layout.require_slot_0 && not (is_row layout slots.(0)) then None
  else
    match scan layout slots with
    | Some slot when is_fading_over_floor layout slots slot -> None
    | read -> read
