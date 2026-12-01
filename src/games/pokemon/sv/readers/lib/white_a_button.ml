let template = "src/games/pokemon/sv/assets/dialog/white-a.png"
let area : Switch.Native_box.t = { x = 1340; y = 860; w = 140; h = 120 }
let id = "sv.white_a_button"

let ink : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let probes ~picture ~template =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.template_match_probe ~ink ~id ~box ~delivery:Every ~template ())
       (Switch.Native_box.probe_box ~picture area))

let max_score = 0.1

let shown m =
  match Effects.probe m id with
  | Some (Wire.Template_match { score; _ }) -> score <= max_score
  | _ -> false
