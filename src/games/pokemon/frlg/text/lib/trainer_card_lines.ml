let tid_digits = 5

(* The ones digit's cell from x 203; its ink from y 20, two rows below the
   cell's top as the money's. *)
let tid_ones_left = 203
let tid_top = 18

let tid_digit k : Text_lines.t =
  {
    id = Printf.sprintf "card_tid.%d" k;
    left = tid_ones_left - (Text_lines.digit_width * k);
    indent = 0;
    glyph_top = tid_top;
    width = Text_lines.digit_width;
  }

let tid_max_score = 0.04
