let arrow : Switch.Native_box.t = { x = 1630; y = 888; w = 44; h = 36 }
let arrow_id = "sv.battle_intro_arrow"

let white : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let probes ~picture =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.color_count_probe ~id:arrow_id ~box ~delivery:Every ~min:white.min
           ~max:white.max)
       (Switch.Native_box.probe_box ~picture arrow))

(* The arrow fills about 10% of the box; half that leaves room for blur. *)
let min_white_fraction = 0.04

let shown m =
  match Switch.Color_share.read m arrow_id with
  | Some share -> share >= min_white_fraction
  | None -> false
