module PB = Switch.Picture_box

type target = { id : string; box : Wire.box; template : Effects.template_hash }

let probe_of_target ~picture t =
  Option.map
    (fun box ->
      Wire.template_ncc_probe ~id:t.id ~box ~delivery:Every ~template:t.template
        ())
    (PB.clipped ~picture t.box)

let probes ~picture targets = List.filter_map (probe_of_target ~picture) targets

let score frame id =
  match Effects.probe frame id with
  | Some (Wire.Template_ncc { score; _ }) -> Some score
  | _ -> None

let dip_depth ~resting value =
  if resting <= 0.0 then 0.0
  else Float.max 0.0 (Float.min 1.0 ((resting -. value) /. resting))

let is_blink_dip ~resting ~threshold value =
  resting > 0.0 && threshold > 0.0 && dip_depth ~resting value > threshold
