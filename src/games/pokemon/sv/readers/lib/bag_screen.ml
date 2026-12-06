type t = {
  pocket : int option;
  row : int option;
  top_candy : bool;
  submenu_on_use : bool;
  quantity_box : bool;
  party_cursor : int option;
}

let other_items = 4
let pockets = 10
let list_rows = 10
let party_slots = 6

let closed =
  {
    pocket = None;
    row = None;
    top_candy = false;
    submenu_on_use = false;
    quantity_box = false;
    party_cursor = None;
  }

type channels = {
  yellow_red_lo : int;
  yellow_green_lo : int;
  yellow_blue_hi : int;
  cyan_red_lo : int;
  cyan_red_hi : int;
  cyan_green_lo : int;
  cyan_blue_lo : int;
  light_lo : int;
  green_lo : int;
  green_blue_hi : int;
  channel_max : int;
}

let channels =
  {
    yellow_red_lo = 190;
    yellow_green_lo = 150;
    yellow_blue_hi = 90;
    cyan_red_lo = 100;
    cyan_red_hi = 215;
    cyan_green_lo = 190;
    cyan_blue_lo = 210;
    light_lo = 200;
    green_lo = 170;
    green_blue_hi = 120;
    channel_max = 255;
  }

let top = channels.channel_max

let yellow : Wire.color_range =
  {
    min = (channels.yellow_red_lo, channels.yellow_green_lo, 0);
    max = (top, top, channels.yellow_blue_hi);
  }

let cyan : Wire.color_range =
  {
    min = (channels.cyan_red_lo, channels.cyan_green_lo, channels.cyan_blue_lo);
    max = (channels.cyan_red_hi, top, top);
  }

let light : Wire.color_range =
  {
    min = (channels.light_lo, channels.light_lo, channels.light_lo);
    max = (top, top, top);
  }

let green : Wire.color_range =
  { min = (0, channels.green_lo, 0); max = (top, top, channels.green_blue_hi) }

(* Places in the frame: a pocket's icon from its centre's left edge, a row's
   bar from its centre, a slot's cursor from slot 1's. *)
type layout = {
  pocket_x : float;
  pocket_step : float;
  pocket_box : Switch.Native_box.t;
  row_y : float;
  row_step : float;
  row_box : Switch.Native_box.t;
  top_icon : Switch.Native_box.t;
  use_row : Switch.Native_box.t;
  submenu_blank : Switch.Native_box.t;
  quantity : Switch.Native_box.t;
  cursor_box : Switch.Native_box.t;
  slot_step : int;
}

let layout =
  {
    pocket_x = 640.;
    pocket_step = 66.5;
    pocket_box = { x = 0; y = 100; w = 40; h = 40 };
    row_y = 209.;
    row_step = 79.7;
    row_box = { x = 440; y = 0; w = 120; h = 20 };
    top_icon = { x = 284; y = 198; w = 48; h = 44 };
    use_row = { x = 700; y = 255; w = 200; h = 35 };
    submenu_blank = { x = 790; y = 405; w = 150; h = 40 };
    quantity = { x = 920; y = 200; w = 55; h = 40 };
    cursor_box = { x = 18; y = 190; w = 60; h = 55 };
    slot_step = 134;
  }

let place start step i = int_of_float (start +. (step *. float_of_int i))
let pocket_id i = Printf.sprintf "sv.bag.pocket%d" i
let row_id i = Printf.sprintf "sv.bag.row%d" i
let slot_id i = Printf.sprintf "sv.bag.slot%d" (i + 1)
let top_icon_id = "sv.bag.top_icon"
let use_row_id = "sv.bag.use_row"
let submenu_blank_id = "sv.bag.submenu_blank"
let quantity_id = "sv.bag.quantity"

let pocket_box i =
  { layout.pocket_box with x = place layout.pocket_x layout.pocket_step i }

let row_box i = { layout.row_box with y = place layout.row_y layout.row_step i }

let slot_box i =
  Switch.Native_box.shifted ~dy:(i * layout.slot_step) layout.cursor_box

let boxes =
  List.concat
    [
      List.init pockets (fun i -> (pocket_id i, pocket_box i, yellow));
      List.init list_rows (fun i -> (row_id i, row_box i, yellow));
      List.init party_slots (fun i -> (slot_id i, slot_box i, green));
      [
        (top_icon_id, layout.top_icon, cyan);
        (use_row_id, layout.use_row, yellow);
        (submenu_blank_id, layout.submenu_blank, light);
        (quantity_id, layout.quantity, light);
      ];
    ]

let count_probe ~picture (id, area, (range : Wire.color_range)) =
  match Switch.Native_box.probe_box ~picture area with
  | Some box ->
      Some
        (Wire.color_count_probe ~id ~box ~delivery:Every ~min:range.min
           ~max:range.max)
  | None -> None

let probes ~picture = List.filter_map (count_probe ~picture) boxes

type shares = {
  pocket_lit : float;
  pocket_other : float;
  row_lit : float;
  candy : float;
  use_lit : float;
  blank : float;
  quantity_light : float;
  cursor : float;
}

let limits =
  {
    pocket_lit = 0.25;
    pocket_other = 0.15;
    row_lit = 0.4;
    candy = 0.1;
    use_lit = 0.5;
    blank = 0.45;
    quantity_light = 0.6;
    cursor = 0.12;
  }

let share m id = Option.value ~default:0. (Switch.Color_share.read m id)

(* The one index whose share reaches [lit] while every other stays under
   [other]. *)
let only_one m ids ~lit ~other =
  let shares = List.mapi (fun i id -> (i, share m id)) ids in
  match List.filter (fun (_, s) -> s >= lit) shares with
  | [ (i, _) ] when List.for_all (fun (j, s) -> j = i || s < other) shares ->
      Some i
  | _ -> None

let pocket m =
  only_one m
    (List.init pockets pocket_id)
    ~lit:limits.pocket_lit ~other:limits.pocket_other

let row m =
  only_one m
    (List.init list_rows row_id)
    ~lit:limits.row_lit ~other:limits.row_lit

let party_cursor m =
  Option.map succ
    (only_one m
       (List.init party_slots slot_id)
       ~lit:limits.cursor ~other:limits.cursor)

let open_bag m pocket =
  {
    pocket = Some pocket;
    row = row m;
    top_candy = share m top_icon_id >= limits.candy;
    submenu_on_use =
      share m use_row_id >= limits.use_lit
      && share m submenu_blank_id >= limits.blank;
    quantity_box = share m quantity_id >= limits.quantity_light;
    party_cursor = party_cursor m;
  }

let read m = match pocket m with None -> closed | Some p -> open_bag m p
