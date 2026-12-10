let money_max_digits = 6
let quantity_digits = 2

let small_digit_cell id ~left ~glyph_top : Text_lines.t =
  { id; left; indent = 0; glyph_top; width = Text_lines.small_digit_width }

(* The money's ones digit cell from x 67, its ink from y 24 (row 4 of the
   small font's cell), cells 5 apart leftwards: measured on "₽564" and
   "₽2064". *)
let money_ones_left = 67
let money_top = 20

let money_digit k =
  small_digit_cell
    (Printf.sprintf "mart_money.%d" k)
    ~left:(money_ones_left - (Text_lines.small_digit_width * k))
    ~glyph_top:money_top

let quantity_max_score = 0.075

(* The × inks x 139 to 143, then the two digit cells from x 146, the ink from
   y 86: measured on "×01". *)
let quantity_left = 146
let quantity_top = 82

let quantity_digit k =
  small_digit_cell
    (Printf.sprintf "mart_quantity.%d" k)
    ~left:(quantity_left + (Text_lines.small_digit_width * k))
    ~glyph_top:quantity_top
