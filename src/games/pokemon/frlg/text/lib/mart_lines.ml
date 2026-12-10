let money_max_digits = 6
let quantity_digits = 2

let small_digit_cell id ~left ~glyph_top : Text_lines.t =
  { id; left; indent = 0; glyph_top; width = Text_lines.small_digit_width }

(* The money is right-aligned, the yen sign just left of its first digit: the
   cell past that digit shows the sign, which no digit matches (0.12 and up).
   Ones cell from x 67, the ink from y 24 (row 4 of the small font's cell),
   cells 5 apart leftwards. Right digits score 0.032 at most on full-size
   Switch captures; a 640x360 record's score 0.04 to 0.08. *)
let money_ones_left = 67
let money_top = 20

let money_digit k =
  small_digit_cell
    (Printf.sprintf "mart_money.%d" k)
    ~left:(money_ones_left - (Text_lines.small_digit_width * k))
    ~glyph_top:money_top

(* The right digit scores 0.064 at most on 640x360 records (0.037 for most), a
   cell with no box 0.107 at least. *)
let quantity_max_score = 0.075

(* The × inks x 139 to 143, then the two digit cells from x 146, the ink from
   y 86. *)
let quantity_left = 146
let quantity_top = 82

let quantity_digit k =
  small_digit_cell
    (Printf.sprintf "mart_quantity.%d" k)
    ~left:(quantity_left + (Text_lines.small_digit_width * k))
    ~glyph_top:quantity_top
