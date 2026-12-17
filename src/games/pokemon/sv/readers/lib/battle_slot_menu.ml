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
  unread_rows_need_steady : bool;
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

(* The rows are translucent: over a bright battle court they read anywhere
   from (44, 80, 104) to (114, 133, 143) as the menu fades in and the camera
   moves, too bright for the dark navy range. What stays is the order of the
   channels: blue over green over red; over sand blue is only 16 over red and
   green 8 over red. A grey-red gym floor ((82, 61, 63), (76, 68, 77)) stays
   out. *)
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

(* Over orange sand the translucent rows lose their blue and read grey, so no
   channel order holds. What stays is a dark, even patch: channels at most 90
   and within about 11 of each other, the stddevs summing to about 9. A
   grey-red gym floor is as dark and as neutral but textured (stddevs summing
   to 21.5 or more), so the stddev keeps it out where the hue cannot. *)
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

(* Over bright green grass (Area Zero's crater floor) the translucent rows
   take the grass's green and read about (55, 96, 90): green up to 7 over
   blue, where {!is_lit_navy} wants blue over green, and green just past
   {!is_navy}'s 95. What stays is red far under both (green 39 or more over
   it, blue 34 or more) with green and blue close. Bare grass ((90, 175, 60))
   has blue under red. *)
type bright_ground_limits = {
  r_max : float;
  channel_max : float;
  g_over_r : float;
  b_over_r : float;
  g_over_b_max : float;
}

let bright_ground =
  {
    r_max = 90.;
    channel_max = 135.;
    g_over_r = 18.;
    b_over_r = 14.;
    g_over_b_max = 25.;
  }

let is_bright_ground_navy (c : Wire.rgb) =
  c.r <= bright_ground.r_max
  && c.g <= bright_ground.channel_max
  && c.b <= bright_ground.channel_max
  && c.g -. c.r >= bright_ground.g_over_r
  && c.b -. c.r >= bright_ground.b_over_r
  && c.g -. c.b <= bright_ground.g_over_b_max
  && c.b -. c.g <= lit_b_over_g

let is_navy_row layout (s : Switch.Solid_color.stats) =
  (is_navy s.mean || is_lit_navy s.mean || is_bright_ground_navy s.mean)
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

(* A row in navy's hue order (blue over green over red, as {!is_lit_navy}) is
   the menu's own: the tinted floor's rows have green under red. A steady menu
   over a dark forest can look textured and tinted, but keeps a navy row. *)
let has_navy_hue_row layout slots =
  Array.exists
    (function
      | Some s ->
          (not (is_selected s)) && is_navy_row layout s && is_lit_navy s.mean
      | None -> false)
    slots

let is_fading_over_floor layout slots slot =
  match slots.(slot) with
  | Some s ->
      layout.dark_even_rows
      && (not (is_steady s))
      && Array.exists (is_tinted_dark_row layout) slots
      && not (has_navy_hue_row layout slots)
  | None -> false

(* Slot 0 of the move menu sits on the floor above the action menu, so it
   must read yellow or navy: a dark, even floor there is not a row. *)
let is_strict_row layout = function
  | Some s -> is_selected s || is_navy_row layout s
  | None -> false

(* A row the probe cannot read is still dim: no channel brighter than a dark,
   even row's. *)
let is_dim (s : Switch.Solid_color.stats) =
  Float.max s.mean.r (Float.max s.mean.g s.mean.b) <= dark.channel_max

type scanned = { selected : int option; rows : int; unread : int }

let take_selected acc idx =
  match acc.selected with
  | None -> Some { acc with selected = Some idx }
  | Some _ -> None

(* One slot's part of the scan: [None] when it rules the menu out. *)
let scan_slot layout acc idx = function
  | Some s when is_selected s -> take_selected acc idx
  | Some s when is_unselected layout s -> Some { acc with rows = acc.rows + 1 }
  | _ when not layout.unread_rows_need_steady -> Some acc
  | Some s when is_dim s -> Some { acc with unread = acc.unread + 1 }
  | _ -> None

let scan layout slots =
  let rec go idx acc =
    if idx >= layout.slot_count then Some acc
    else Option.bind (scan_slot layout acc idx slots.(idx)) (go (idx + 1))
  in
  go 0 { selected = None; rows = 0; unread = 0 }

(* A row the probe cannot read (a high-contrast edge of the scene behind the
   translucent row, as a Pokémon's outline against sand) is let through, with
   [unread_rows_need_steady], only under a steady yellow row: a menu fading in
   or flashing out is never read with a row missing. *)
let accepts layout slots = function
  | Some { selected = Some slot; rows; unread } ->
      rows >= layout.min_navy
      && ((not layout.unread_rows_need_steady)
         || unread = 0
         || Option.fold ~none:false ~some:is_steady slots.(slot))
      && not (is_fading_over_floor layout slots slot)
  | _ -> false

(* A greyed row (a move with 0 PP) may be any dim, lightly textured row, slot
   0 included: greyed rows reach 107 with stddevs to 41, while a scene behind a
   red patch is brighter or busier. *)
type greyed_limits = { channel_max : float; stddev_max : float }

let greyed_row = { channel_max = 112.; stddev_max = 45. }

let is_dim_textured (s : Switch.Solid_color.stats) =
  Float.max s.mean.r (Float.max s.mean.g s.mean.b) <= greyed_row.channel_max
  && Switch.Solid_color.sum s.stddev <= greyed_row.stddev_max

let is_greyed_row layout = function
  | Some s ->
      (not (is_selected s)) && (is_unselected layout s || is_dim_textured s)
  | None -> false

let slot_0_ok layout ~greyed slots =
  (not layout.require_slot_0)
  || is_strict_row layout slots.(0)
  || (List.mem 0 greyed && is_greyed_row layout slots.(0))

let read ?(greyed = []) layout m =
  let slots =
    Array.init layout.slot_count (fun slot ->
        Switch.Solid_color.stats m (id_of layout slot))
  in
  let scanned = scan layout slots in
  if not (slot_0_ok layout ~greyed slots) then None
  else if accepts layout slots scanned then
    Option.bind scanned (fun s -> s.selected)
  else None

(* A row under no cursor: read, not yellow, and navy or dark and even. *)
let is_plain_row layout = function
  | Some s -> (not (is_selected s)) && is_unselected layout s
  | None -> false

let without_cursor layout m ~greyed =
  let slots =
    Array.init layout.slot_count (fun slot ->
        Switch.Solid_color.stats m (id_of layout slot))
  in
  let row_ok slot s =
    if List.mem slot greyed then is_greyed_row layout s
    else is_plain_row layout s
  in
  Array.length slots > 0
  && Array.for_all Fun.id (Array.mapi row_ok slots)
  && slot_0_ok layout ~greyed slots
