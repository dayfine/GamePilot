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

let probes = Cursor_column.probes cursor
let row m = Cursor_column.row cursor m
