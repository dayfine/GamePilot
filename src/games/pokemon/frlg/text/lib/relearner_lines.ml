(* The names from x 160, one arrow right of the window's left edge at x 152;
   its right edge is at x 232. *)
let left = 160
let width = 72

let row i : Text_lines.t =
  {
    id = Printf.sprintf "relearner.%d" i;
    left;
    indent = 0;
    glyph_top = Frlg_readers.Relearner_list.row_top i;
    width;
  }
