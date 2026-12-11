let layout : Battle_slot_menu.layout =
  {
    id_prefix = "sv.battle_move_menu";
    slot_count = 4;
    box_x = 1760;
    box_w = 80;
    box_h = 20;
    row_top_0 = 620;
    row_pitch = 110;
    navy_stddev_max = 55.;
    min_navy = 1;
    unread_rows_need_steady = false;
    require_slot_0 = true;
    dark_even_rows = true;
  }

(* Each row's PP pill, below its name: x 1760 to 1860, 47 below the row's
   probe. Its left part and the PP digits. *)
let pill_id slot = Printf.sprintf "sv.battle_move_menu.pp.%d" slot
let pill_dy = 47
let pill_w = 100

let pill_box slot : Switch.Native_box.t =
  {
    x = layout.box_x;
    y = layout.row_top_0 + (slot * layout.row_pitch) + pill_dy;
    w = pill_w;
    h = layout.box_h;
  }

let probes ~picture =
  Battle_slot_menu.probes layout ~picture
  @ List.concat
      (List.init layout.slot_count (fun slot ->
           Switch.Box_color.probe ~picture ~id:(pill_id slot) (pill_box slot)))

(* A move with no PP left has its row greyed (no yellow under the cursor) and
   its pill dark red with bright red digits: about (149, 69, 67) with stddevs
   (64, 16, 14) over grass. Red stands 45 or more over green and blue, green and blue stay within 20 of
   each other (an orange icon's do not), and only red varies (the digits).
   Scenery passes this test now and then; the rows' test keeps it out. *)
type red_pill_limits = {
  red_over_rest_min : float;
  green_blue_spread_max : float;
  red_stddev_min : float;
  green_blue_stddev_max : float;
}

let red_pill =
  {
    red_over_rest_min = 45.;
    green_blue_spread_max = 20.;
    red_stddev_min = 25.;
    green_blue_stddev_max = 30.;
  }

let is_red_pill (s : Switch.Solid_color.stats) =
  s.mean.r -. Float.max s.mean.g s.mean.b >= red_pill.red_over_rest_min
  && Float.abs (s.mean.g -. s.mean.b) <= red_pill.green_blue_spread_max
  && s.stddev.r >= red_pill.red_stddev_min
  && s.stddev.g <= red_pill.green_blue_stddev_max
  && s.stddev.b <= red_pill.green_blue_stddev_max

let red_pill_slots m =
  List.filter
    (fun slot ->
      Option.fold ~none:false ~some:is_red_pill
        (Switch.Solid_color.stats m (pill_id slot)))
    (List.init layout.slot_count Fun.id)

(* With no yellow row the cursor is on the one move with no PP left. Two such
   moves leave the cursor unknown. *)
let zero_pp_cursor m =
  match red_pill_slots m with
  | [ slot ] when Battle_slot_menu.without_cursor layout m ~greyed:slot ->
      Some slot
  | _ -> None

let read m =
  match Battle_slot_menu.read layout m ~greyed:(red_pill_slots m) with
  | Some slot -> Some slot
  | None -> zero_pp_cursor m

(* A pill shows its PP digits ("10/10") when its channels' standard
   deviations sum to this much: a plain row, as an action menu's Bag and Run
   rows put under pills 2 and 3, sums to far less. *)
let pp_digits_stddev_min = 95.

let digits_shown m slot =
  match Switch.Solid_color.stats m (pill_id slot) with
  | Some s -> Switch.Solid_color.sum s.stddev >= pp_digits_stddev_min
  | None -> false

let pills_with_digits m =
  List.filter (digits_shown m) (List.init layout.slot_count Fun.id)

let shown_with_pp m =
  match read m with
  | Some s when List.exists (fun slot -> slot >= 2) (pills_with_digits m) ->
      Some s
  | _ -> None
