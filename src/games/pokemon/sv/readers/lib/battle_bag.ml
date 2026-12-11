(* The Bag is told by its header's mean colour (where Bag_menu reads the
   overworld Bag's): Scarlet's orange, about (217, 99, 4), or Violet's purple
   (not yet seen in a battle). The list: rows 81 px apart from y 180; a
   highlighted row is a yellow bar, read as 50% yellow over a strip past the
   item names and above where a box opens (row 0 reads 100%, unlit rows 0%). *)

type t = Closed | List of int option | Use_box of int

let rows = 6
let lit = 0.5

type channels = {
  yellow_red_lo : int;
  yellow_green_lo : int;
  yellow_blue_hi : int;
  light_lo : int;
  channel_max : int;
}

let channels =
  {
    yellow_red_lo = 190;
    yellow_green_lo = 150;
    yellow_blue_hi = 90;
    light_lo = 200;
    channel_max = 255;
  }

let top = channels.channel_max

let yellow : Wire.color_range =
  {
    min = (channels.yellow_red_lo, channels.yellow_green_lo, 0);
    max = (top, top, channels.yellow_blue_hi);
  }

let light : Wire.color_range =
  {
    min = (channels.light_lo, channels.light_lo, channels.light_lo);
    max = (top, top, top);
  }

(* Row 0's boxes (1080p); row [i]'s are [i * row_step] lower. *)
type layout = {
  row_step : int;
  bar : Switch.Native_box.t;
  use_line : Switch.Native_box.t;
  cancel_line : Switch.Native_box.t;
}

let layout =
  {
    row_step = 81;
    bar = { x = 620; y = 186; w = 240; h = 21 };
    use_line = { x = 760; y = 261; w = 160; h = 30 };
    cancel_line = { x = 760; y = 312; w = 160; h = 57 };
  }

let bar_id i = Printf.sprintf "sv.battle_bag.row%d" i
let use_id i = Printf.sprintf "sv.battle_bag.use%d" i
let cancel_id i = Printf.sprintf "sv.battle_bag.cancel%d" i
let at i box = Switch.Native_box.shifted ~dy:(i * layout.row_step) box

let boxes =
  List.concat
    (List.init rows (fun i ->
         [
           (bar_id i, at i layout.bar, yellow);
           (use_id i, at i layout.use_line, yellow);
           (cancel_id i, at i layout.cancel_line, light);
         ]))

let count_probe ~picture (id, area, (range : Wire.color_range)) =
  match Switch.Native_box.probe_box ~picture area with
  | Some box ->
      Some
        (Wire.color_count_probe ~id ~box ~delivery:Every ~min:range.min
           ~max:range.max)
  | None -> None

let header_id = "sv.battle_bag.header"
let header_box : Switch.Native_box.t = { x = 600; y = 15; w = 300; h = 35 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:header_id header_box
  @ List.filter_map (count_probe ~picture) boxes

(* The header's mean: Scarlet's orange read (217, 99, 4) on run frames, so red
   from 170 and green 60 to 140 with blue at most 50 hold under a capture
   card's shifts (red 193 to 239, green 87 to 111); Violet's purple, about
   (151, 60, 228) on the overworld Bag ({!Bag_menu}), as widely. *)
type header_limits = {
  scarlet_r_lo : float;
  scarlet_g_lo : float;
  scarlet_g_hi : float;
  scarlet_b_hi : float;
  violet_r_lo : float;
  violet_r_hi : float;
  violet_g_hi : float;
  violet_b_lo : float;
}

let header_limits =
  {
    scarlet_r_lo = 170.;
    scarlet_g_lo = 60.;
    scarlet_g_hi = 140.;
    scarlet_b_hi = 50.;
    violet_r_lo = 105.;
    violet_r_hi = 195.;
    violet_g_hi = 105.;
    violet_b_lo = 180.;
  }

let header_colour (c : Wire.rgb) =
  let l = header_limits in
  let scarlet =
    c.r >= l.scarlet_r_lo && c.g >= l.scarlet_g_lo && c.g <= l.scarlet_g_hi
    && c.b <= l.scarlet_b_hi
  and violet =
    c.r >= l.violet_r_lo && c.r <= l.violet_r_hi && c.g <= l.violet_g_hi
    && c.b >= l.violet_b_lo
  in
  scarlet || violet

let header_mean m =
  Option.map
    (fun (s : Switch.Solid_color.stats) -> s.mean)
    (Switch.Solid_color.stats m header_id)

let header_shown m = Option.fold ~none:false ~some:header_colour (header_mean m)
let share m id = Option.value ~default:0. (Switch.Color_share.read m id)
let bar_share m i = share m (bar_id i)
let use_share m i = share m (use_id i)
let cancel_share m i = share m (cancel_id i)

(* The box: a white panel from about 11 px under its row's top, Use on its
   first line and Cancel under it. With the cursor on Use, the Use line is
   yellow under the row's bar (read 50%: 100% there, 0% on Cancel) and the
   Cancel line white (read 50% light: 100% there, 0% while the box fades in).
   The row's own bar must be lit too: a box on the row above covers the same
   places. *)
let box_on m i =
  bar_share m i >= lit && use_share m i >= lit && cancel_share m i >= lit

let first_where f = List.find_opt f (List.init rows Fun.id)

let list_row m =
  match List.filter (fun i -> bar_share m i >= lit) (List.init rows Fun.id) with
  | [ i ] -> Some i
  | _ -> None

let read m =
  if not (header_shown m) then Closed
  else
    match first_where (box_on m) with
    | Some i -> Use_box i
    | None -> List (list_row m)

let row m = match read m with List r -> r | Closed | Use_box _ -> None

let use_box m =
  match read m with Use_box i -> Some i | Closed | List _ -> None

(* The party column left of the list, once an item's Use asks "Which Pokémon
   will you use it on": a yellow-green arrow left of the member the cursor is
   on. Its left edge, read 50% lime over a strip 7 px wide (row 0 reads 64% to
   100% on 640-wide run frames and their shifts, other rows 0%), 135 px apart. Only
   row 0 has been seen lit (every heal so far went on the lead); the other
   rows' boxes are row 0's moved down by the pitch, so a misplaced box reads no
   cursor rather than another row. *)
let party_rows = 6
let party_row_step = 135
let party_arrow_box : Switch.Native_box.t = { x = 30; y = 189; w = 7; h = 54 }
let lime_red_lo = 170
let lime_green_lo = 200
let lime_blue_hi = 120

let lime : Wire.color_range =
  { min = (lime_red_lo, lime_green_lo, 0); max = (top, top, lime_blue_hi) }

let party_id i = Printf.sprintf "sv.battle_bag.party%d" i

let party_box i =
  ( party_id i,
    Switch.Native_box.shifted ~dy:(i * party_row_step) party_arrow_box,
    lime )

let party_cursor_probes ~picture =
  List.filter_map (count_probe ~picture) (List.init party_rows party_box)

let party_share m i = share m (party_id i)

let party_cursor m =
  if not (header_shown m) then None
  else
    match
      List.filter
        (fun i -> party_share m i >= lit)
        (List.init party_rows Fun.id)
    with
    | [ i ] -> Some i
    | _ -> None
