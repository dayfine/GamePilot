type template = { id : string; asset : string; area : Switch.Native_box.t }

type prompt = {
  question : template;
  advance : template;
  yes_selected : template;
}

let assets = "src/games/pokemon/swsh/assets/"
let asset filename id area = { id; asset = assets ^ filename ^ ".png"; area }

(* Tight search areas around the English labels, measured at 1080p on Shield.
   The Yes template includes the dark selected pill and its white lettering. *)
let max_lair_explanation =
  {
    question =
      asset "max-lair-explanation-question" "swsh.max_lair.explanation_question"
        { x = 394; y = 884; w = 564; h = 68 };
    advance =
      asset "max-lair-dialog-advance" "swsh.max_lair.dialog_advance"
        { x = 1479; y = 974; w = 64; h = 54 };
    yes_selected =
      asset "max-lair-explanation-yes" "swsh.max_lair.explanation_yes"
        { x = 1316; y = 705; w = 217; h = 48 };
  }

let try_dynamax_adventure =
  asset "max-lair-adventure-objective" "swsh.max_lair.adventure_objective"
    { x = 721; y = 907; w = 474; h = 66 }

let prompts = [ ("max_lair_explanation", max_lair_explanation) ]
let objectives = [ ("try_dynamax_adventure", try_dynamax_adventure) ]
let prompt name = List.assoc_opt name prompts
let objective name = List.assoc_opt name objectives
let prompt_templates p = [ p.question; p.advance; p.yes_selected ]
let file template = template.asset

let probe ~picture template ~hash =
  Option.map
    (fun box ->
      Wire.template_match_probe ~id:template.id ~box ~delivery:Every
        ~template:hash ())
    (Switch.Native_box.probe_box ~picture template.area)

let max_score = 0.025

let shown template m =
  match Effects.probe m template.id with
  | Some (Wire.Template_match { score; _ }) -> score <= max_score
  | _ -> false

let question_ready prompt m =
  shown prompt.question m
  && (shown prompt.advance m || shown prompt.yes_selected m)

let yes_selected prompt m =
  shown prompt.question m && shown prompt.yes_selected m
