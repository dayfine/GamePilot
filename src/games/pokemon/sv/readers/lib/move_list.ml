type kind = Remember_list | Forget_list
type t = { kind : kind; cursor : int; cursor_icon : Wire.rgb option }

(* Rows' y are 81.5 px apart: [row_top + (row * row_pitch_x2) / 2]. *)
type layout = {
  rows : int;
  row_pitch_x2 : int;
  strip : Switch.Native_box.t;
  icon_x : int;
  icon_y : int;
  panel : Switch.Native_box.t;
  new_mark : Switch.Native_box.t;
}

let layout =
  {
    rows = 5;
    row_pitch_x2 = 163;
    strip = { x = 222; y = 240; w = 9; h = 42 };
    icon_x = 156;
    icon_y = 231;
    panel = { x = 1080; y = 150; w = 60; h = 20 };
    new_mark = { x = 612; y = 588; w = 12; h = 15 };
  }

(* The right panel: about (196, 201, 204), flat. *)
type grey = { lo : float; hi : float; max_spread : float; max_stddev : float }

let grey = { lo = 150.; hi = 245.; max_spread = 35.; max_stddev = 15. }

(* The NEW mark: about (252, 69, 66). *)
type red = { min_r : float; min_r_over_g : float; min_r_over_b : float }

let red = { min_r = 180.; min_r_over_g = 100.; min_r_over_b = 100. }
let row_offset row = row * layout.row_pitch_x2 / 2
let strip_id row = Printf.sprintf "sv.move_list.row%d" row
let icon_id row = Printf.sprintf "sv.move_list.icon%d" row
let panel_id = "sv.move_list.panel"
let new_mark_id = "sv.move_list.new"

let probes ~picture =
  let rows = List.init layout.rows Fun.id in
  List.concat_map
    (fun row ->
      Switch.Box_color.probe ~picture ~id:(strip_id row)
        (Switch.Native_box.shifted ~dy:(row_offset row) layout.strip)
      @ Type_icon.probes ~picture ~id:(icon_id row) ~x:layout.icon_x
          ~y:(layout.icon_y + row_offset row))
    rows
  @ Switch.Box_color.probe ~picture ~id:panel_id layout.panel
  @ Switch.Box_color.probe ~picture ~id:new_mark_id layout.new_mark

let is_grey (s : Switch.Solid_color.stats) =
  let channels = [ s.mean.r; s.mean.g; s.mean.b ] in
  let low = List.fold_left Float.min Float.infinity channels in
  let high = List.fold_left Float.max Float.neg_infinity channels in
  low >= grey.lo && high <= grey.hi
  && high -. low <= grey.max_spread
  && Switch.Solid_color.sum s.stddev <= grey.max_stddev

let is_red (s : Switch.Solid_color.stats) =
  s.mean.r >= red.min_r
  && s.mean.r -. s.mean.g >= red.min_r_over_g
  && s.mean.r -. s.mean.b >= red.min_r_over_b

let read_with m id test =
  Option.fold ~none:false ~some:test (Switch.Box_color.read m id)

let cursor m =
  let strips =
    List.init layout.rows (fun row -> Switch.Box_color.read m (strip_id row))
  in
  if List.exists Option.is_none strips then None
  else
    Menu_colors.lit_among ~dark:Menu_colors.dark_blue
      (List.filter_map Fun.id strips)

let kind m =
  if read_with m new_mark_id is_red then Forget_list else Remember_list

let at_cursor m cursor =
  { kind = kind m; cursor; cursor_icon = Type_icon.read m ~id:(icon_id cursor) }

let read m =
  if read_with m panel_id is_grey then Option.map (at_cursor m) (cursor m)
  else None
