(* Window 6 at tile (19, 1), so pixel (152, 8): its rows start at the top and
   are the normal font's 14 apart, the arrow at x 0 and the names at x 8. *)
let rows = 7
let first_top = 8
let pitch = 14
let row_top i = first_top + (pitch * i)
let arrow_left = 152.
let arrow_width = 7.
let arrow_height = 11.

(* The arrow's glyph starts under the cell's blank top rows. *)
let arrow_drop = 2

let row_box i =
  Game_pixels.box
    {
      x = arrow_left;
      y = float_of_int (row_top i + arrow_drop);
      w = arrow_width;
      h = arrow_height;
    }

let cursor =
  Cursor_column.make ~prefix:"relearner_list" (List.init rows row_box)

let panel_id = "relearner_list.panel"

(* The move's panel left of the list, right of its EFFECT label: plain mint in
   two shades of stripe, r 179 g 251 b 228 on average. *)
let panel_left = 44.
let panel_top = 45.
let panel_width = 72.
let panel_height = 6.

let panel_box =
  Game_pixels.box
    { x = panel_left; y = panel_top; w = panel_width; h = panel_height }

let mint : Color_count.range =
  { low = { r = 130; g = 205; b = 185 }; high = { r = 215; g = 255; b = 255 } }

let min_panel_share = 0.8

let probes =
  Color_count.probe ~id:panel_id panel_box mint :: Cursor_column.probes cursor

let panel m =
  match Color_count.share m panel_id with
  | Some share -> share >= min_panel_share
  | None -> false

let row m = if panel m then Cursor_column.row cursor m else None
