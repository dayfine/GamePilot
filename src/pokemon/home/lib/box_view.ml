module F = Frame_box
open Switch.Solid_color

type pane = Home_box | Game_box
type slot = { pane : pane; row : int; col : int }

let columns = 6
let slot_rows = 5

type templates = Box_counter.templates = {
  slash : Effects.template_hash;
  digits : (int * Effects.template_hash) list;
}

let complete = Box_counter.complete
let shown = Box_counter.shown
let number = Box_counter.number
let counter_to_string = Box_counter.counter_to_string

type rgb_bounds = {
  min_r : int;
  min_g : int;
  min_b : int;
  max_r : int;
  max_g : int;
  max_b : int;
}

let multi_select_id = "home.box.multi_select"
let multi_select_box : F.t = { x = 915; y = 4; w = 90; h = 12 }

let multi_select_rgb =
  { min_r = 0; min_g = 140; min_b = 0; max_r = 80; max_g = 255; max_b = 100 }

let multi_select_min =
  (multi_select_rgb.min_r, multi_select_rgb.min_g, multi_select_rgb.min_b)

let multi_select_max =
  (multi_select_rgb.max_r, multi_select_rgb.max_g, multi_select_rgb.max_b)

(* Slots: 56 px round, on a 1920x1080 frame. *)
type slot_geom = {
  frame_width : float;
  frame_height : float;
  home_left : float;
  game_left : float;
  col_pitch : float;
  first_row : float;
  row_pitch : float;
  slot_half : int;
}

let sg =
  {
    frame_width = 1920.;
    frame_height = 1080.;
    home_left = 0.073;
    game_left = 0.5635;
    col_pitch = 0.0725;
    first_row = 0.228;
    row_pitch = 0.112;
    slot_half = 28;
  }

let centre s =
  let left =
    match s.pane with Home_box -> sg.home_left | Game_box -> sg.game_left
  in
  ( Float.to_int
      (sg.frame_width *. (left +. (sg.col_pitch *. float_of_int s.col))),
    Float.to_int
      (sg.frame_height *. (sg.first_row +. (sg.row_pitch *. float_of_int s.row)))
  )

let slot_box s : F.t =
  let cx, cy = centre s in
  {
    x = cx - sg.slot_half;
    y = cy - sg.slot_half;
    w = 2 * sg.slot_half;
    h = 2 * sg.slot_half;
  }

let pane_name = function Home_box -> "home" | Game_box -> "game"

let slot_id s =
  Printf.sprintf "home.slot.%s.%d.%d" (pane_name s.pane) s.row s.col

let cursor_id s =
  Printf.sprintf "home.cursor.%s.%d.%d" (pane_name s.pane) s.row s.col

let all_slots pane =
  List.init (columns * slot_rows) (fun i ->
      { pane; row = i / columns; col = i mod columns })

let probes t =
  Box_counter.probes t
  @ F.count_probe multi_select_id multi_select_box ~min:multi_select_min
      ~max:multi_select_max
    :: List.map
         (fun s -> F.stats_probe (slot_id s) (slot_box s))
         (all_slots Home_box @ all_slots Game_box)

(* The arrow's box over a slot, tall enough for its bob. Its box overlaps the
   bottom of the row above. *)
let arrow_half = 25
let arrow_above = 112
let arrow_height = 54

let arrow_green =
  Wire.Line_shares.
    [
      { weights = (0, 1, 0); op = Greater; value = 150 };
      { weights = (-1, 1, 0); op = Greater; value = 60 };
      { weights = (0, 1, -1); op = Greater; value = 60 };
    ]

let arrow_box s : F.t =
  let cx, cy = centre s in
  {
    x = cx - arrow_half;
    y = cy - arrow_above;
    w = 2 * arrow_half;
    h = arrow_height;
  }

let cursor_probes s =
  Result.to_list
    (Wire.line_shares_probe ~id:(cursor_id s)
       ~box:(F.box (arrow_box s))
       ~delivery:Every ~test:arrow_green)

(* Empty is flat and light. Empty slots read a stddev sum of 20 at most; the
   palest Pokémon, Mew, 42. *)
let max_empty_stddev = 25.
let min_empty_sum = 550.

let empty m s =
  match stats m (slot_id s) with
  | Some st -> sum st.stddev <= max_empty_stddev && sum st.mean >= min_empty_sum
  | None -> false

let occupied m s = Option.is_some (stats m (slot_id s)) && not (empty m s)
let pane_empty m pane = List.for_all (empty m) (all_slots pane)
let pane_occupied m pane = List.exists (occupied m) (all_slots pane)
let min_multi_select = 0.4

let multi_select m =
  Option.fold ~none:false
    ~some:(fun share -> share >= min_multi_select)
    (Switch.Color_share.read m multi_select_id)

(* The tooltip's green underline over a neighbour reads 0.08 at most. *)
let min_arrow = 0.15

let cursor_at m s =
  match Effects.probe m (cursor_id s) with
  | Some (Wire.Line_shares { rows; _ }) when rows <> [] ->
      List.fold_left ( +. ) 0. rows /. float_of_int (List.length rows)
      >= min_arrow
  | Some _ | None -> false

let cursor_slot m pane = List.find_opt (cursor_at m) (all_slots pane)

type order = Right_to_left | Left_to_right

let scan = function
  | Left_to_right -> List.init columns Fun.id
  | Right_to_left -> List.rev (List.init columns Fun.id)

let first_empty m order =
  List.find_opt (empty m)
    (List.concat_map
       (fun col ->
         List.init slot_rows (fun row -> { pane = Home_box; row; col }))
       (scan order))

let place_to_string s = Printf.sprintf "row %d column %d" (s.row + 1) (s.col + 1)

let slot_to_string s =
  Printf.sprintf "%s box row %d column %d"
    (match s.pane with Home_box -> "HOME's" | Game_box -> "the game's")
    (s.row + 1) (s.col + 1)
