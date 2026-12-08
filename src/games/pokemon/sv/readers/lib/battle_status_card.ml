type target = { name : string; template : string }

let top_id = "sv.battle_status_card.top"
let bottom_id = "sv.battle_status_card.bottom"
let target_probe_id t = "sv.battle_status_card.species." ^ t.name
let top_box : Switch.Native_box.t = { x = 930; y = 135; w = 110; h = 40 }
let bottom_box : Switch.Native_box.t = { x = 835; y = 855; w = 250; h = 35 }
let sprite_box : Switch.Native_box.t = { x = 830; y = 195; w = 260; h = 215 }
let default_min_score = 0.75

let target_probe ~picture t =
  match Switch.Native_box.probe_box ~picture sprite_box with
  | None -> []
  | Some box ->
      [
        Wire.template_ncc_probe ~id:(target_probe_id t) ~box ~delivery:Every
          ~template:t.template ();
      ]

let probes ~picture ~targets =
  Switch.Box_color.probe ~picture ~id:top_id top_box
  @ Switch.Box_color.probe ~picture ~id:bottom_id bottom_box
  @ List.concat_map (target_probe ~picture) targets

let navy_r_max = 65.
let navy_g_max = 85.
let navy_b_min = 45.
let navy_b_max = 105.
let navy_b_over_r = 15.
let navy_stddev_max = 75.

let is_navy (s : Switch.Solid_color.stats) =
  s.mean.r <= navy_r_max && s.mean.g <= navy_g_max && s.mean.b >= navy_b_min
  && s.mean.b <= navy_b_max
  && s.mean.b -. s.mean.r >= navy_b_over_r
  && Switch.Solid_color.sum s.stddev <= navy_stddev_max

let yellow_r_min = 220.
let yellow_g_min = 190.
let yellow_b_max = 45.
let yellow_stddev_max = 60.

let is_yellow (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow_r_min && s.mean.g >= yellow_g_min
  && s.mean.b <= yellow_b_max
  && Switch.Solid_color.sum s.stddev <= yellow_stddev_max

let is_open m =
  match
    (Switch.Solid_color.stats m top_id, Switch.Solid_color.stats m bottom_id)
  with
  | Some top, Some bot -> is_navy top && is_yellow bot
  | _ -> false

let score_of (m : Effects.measurements) t =
  match List.assoc_opt (target_probe_id t) m.probes with
  | Some (Wire.Template_ncc { score; _ }) -> Some (t.name, score)
  | _ -> None

let scores m targets = List.filter_map (score_of m) targets

let pick_best ~min_score best (name, score) =
  if score < min_score then best
  else
    match best with
    | Some (_, cur) when score <= cur -> best
    | _ -> Some (name, score)

let match_target ?(min_score = default_min_score) m targets =
  if not (is_open m) then None
  else List.fold_left (pick_best ~min_score) None (scores m targets)
