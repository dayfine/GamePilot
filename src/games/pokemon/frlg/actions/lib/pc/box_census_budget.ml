module W = Pc_box_walk
module D = Pc_deposit_steps

let max_summary_looks = 12
let max_return_looks = 20

(* Looks at a box's grid until two read alike; past them every slot is
   visited. *)
let max_survey_looks = 6

(* The most presses that move the hand in one box: DOWN from the title, five
   along its row, and the walk's 29 between slots. *)
let max_box_moves = 35

(* Looks for the Pokémon's menu to show after A, as for the way back. *)
let max_menu_waits = 20
let opening_looks = 240

(* 10 s: a census that ends waits 9 looks at most. *)
let max_off_box_looks = 20

(* A box change: its presses, each waiting out a screen that does not
   settle. *)
let box_change_looks = W.box_change_presses * D.max_others

(* A summary: its menu, DOWN and A, the summary's looks and the way back. *)
let summary_looks =
  max_menu_waits + W.menu_reads + 2 + max_summary_looks + max_return_looks

let box_looks = max_survey_looks + max_box_moves + (W.box_slots * W.blank_reads)

let max_looks ~summaries =
  opening_looks
  + (W.total_boxes * box_looks)
  + ((W.total_boxes - 1) * box_change_looks)
  + ((summaries + 1) * summary_looks)
