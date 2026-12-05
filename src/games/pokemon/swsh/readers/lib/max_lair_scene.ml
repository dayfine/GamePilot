type templates = {
  question : string;
  advance_arrow : string;
  yes_selected : string;
  objective : string;
}

let question_id = "swsh.max_lair.explanation_question"
let arrow_id = "swsh.max_lair.dialog_advance"
let yes_id = "swsh.max_lair.explanation_yes"
let objective_id = "swsh.max_lair.adventure_objective"

(* Tight search areas around the English labels, measured at 1080p on Shield.
   The Yes template includes the dark selected pill and its white lettering. *)
let question_box : Switch.Native_box.t = { x = 394; y = 884; w = 564; h = 68 }
let arrow_box : Switch.Native_box.t = { x = 1479; y = 974; w = 64; h = 54 }
let yes_box : Switch.Native_box.t = { x = 1316; y = 705; w = 217; h = 48 }
let objective_box : Switch.Native_box.t = { x = 721; y = 907; w = 474; h = 66 }

let probe ~picture id area template =
  Option.map
    (fun box -> Wire.template_match_probe ~id ~box ~delivery:Every ~template ())
    (Switch.Native_box.probe_box ~picture area)

let probes ~picture templates =
  List.filter_map Fun.id
    [
      probe ~picture question_id question_box templates.question;
      probe ~picture arrow_id arrow_box templates.advance_arrow;
      probe ~picture yes_id yes_box templates.yes_selected;
      probe ~picture objective_id objective_box templates.objective;
    ]

let max_score = 0.025

let shown id m =
  match Effects.probe m id with
  | Some (Wire.Template_match { score; _ }) -> score <= max_score
  | _ -> false

let explanation_question = shown question_id
let advance_arrow = shown arrow_id
let yes_selected = shown yes_id
let adventure_objective = shown objective_id
