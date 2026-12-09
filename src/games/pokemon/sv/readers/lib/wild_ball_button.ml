let template = "src/games/pokemon/sv/assets/templates/wild_ball_x.png"
let area : Switch.Native_box.t = { x = 920; y = 910; w = 80; h = 80 }
let id = "sv.wild_ball_button"

let ink : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let probes ~picture ~template =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.template_match_probe ~ink ~id ~box ~delivery:Every ~template ())
       (Switch.Native_box.probe_box ~picture area))

(* Wild menus 0.006 at most, SV's other frames 0.12 at least (the reader's
   tests print the headroom). *)
let max_score = 0.03

let shown m =
  match Effects.probe m id with
  | Some (Wire.Template_match { score; _ }) -> score <= max_score
  | _ -> false
