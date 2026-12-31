type screen = Forget_list | Move_prompt | Stats | Back | Evolving

type context = {
  stats : Effects.measurements -> bool;
  question : Effects.measurements -> bool;
  back : Effects.measurements -> bool;
}

(* The summary screen's moves page, where the move to forget is chosen. *)
let moves_page = 3

let probes =
  Battle_screen.probes @ Battle_yes_no.probes @ Battle_text_arrow.probes
  @ Dark_corners.probes @ Summary_screen.probes @ Move_list_cursor.probes

let forget_list m =
  Summary_screen.page m = Some moves_page && Move_list_cursor.row m <> None

let evolution_question = Battle_yes_no.yes_no_box
let question c m = c.question m || evolution_question m

let classify c m : screen option =
  if forget_list m then Some Forget_list
  else if question c m then Some Move_prompt
  else if c.stats m then Some Stats
  else if c.back m then Some Back
  else if Evolution_screen.evolution_shows m then Some Evolving
  else None
