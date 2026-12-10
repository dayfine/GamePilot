let white_id = "rival_name_list.white"
let rows = 5

(* On the 240x160 screen the list's window spans x 16-112, y 16-96; this
   patch (x 64-100, y 36-46) is white there. *)
let white_box : Wire.box = { x = 0.267; y = 0.225; w = 0.15; h = 0.0625 }

(* The Start menu's arrow box (window at x 176, y 8; the box 1.4 px left of it
   and 0.4 px below) moved to the list's cursor at x 16, y 17 + 16 * row. *)
let game_width = 240.
let game_height = 160.
let arrow_left = 14.6
let arrow_top = 17.4
let row_pitch = 16.
let arrow_w = 0.0369231
let arrow_h = 0.0778846

let row_box row : Wire.box =
  {
    x = arrow_left /. game_width;
    y = (arrow_top +. (row_pitch *. float_of_int row)) /. game_height;
    w = arrow_w;
    h = arrow_h;
  }

let cursor =
  Cursor_column.make ~prefix:"rival_name_list" (List.init rows row_box)

let probes =
  Solid_color.probe ~id:white_id white_box :: Cursor_column.probes cursor

let cursor_row m =
  if Solid_color.holds m white_id (fun s -> Solid_color.is_white s) then
    Cursor_column.row cursor m
  else None
