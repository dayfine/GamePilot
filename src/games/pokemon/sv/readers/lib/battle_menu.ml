let slot_count = 4
let box_x = 1760
let box_w = 100
let box_h = 30
let row_top_0 = 719
let row_pitch = 88
let id_of slot = Printf.sprintf "sv.battle_menu.%d" slot

let slot_box slot : Switch.Native_box.t =
  { x = box_x; y = row_top_0 + (slot * row_pitch); w = box_w; h = box_h }

let probes ~picture =
  List.init slot_count (fun slot ->
      Switch.Box_color.probe ~picture ~id:(id_of slot) (slot_box slot))
  |> List.concat

let yellow_r_min = 200.
let yellow_g_min = 165.
let yellow_b_max = 60.

let is_selected (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow_r_min && s.mean.g >= yellow_g_min
  && s.mean.b <= yellow_b_max

let navy_r_max = 75.
let navy_g_max = 95.
let navy_b_min = 50.
let navy_b_max = 120.
let navy_stddev_max = 30.

let is_unselected (s : Switch.Solid_color.stats) =
  s.mean.r <= navy_r_max && s.mean.g <= navy_g_max && s.mean.b >= navy_b_min
  && s.mean.b <= navy_b_max
  && Switch.Solid_color.sum s.stddev <= navy_stddev_max

let read_slot m slot = Switch.Solid_color.stats m (id_of slot)

let classify slots =
  let rec go idx selected navy_count =
    if idx >= slot_count then
      if navy_count = slot_count - 1 then selected else None
    else
      match slots.(idx) with
      | Some s when is_selected s -> (
          match selected with
          | None -> go (idx + 1) (Some idx) navy_count
          | Some _ -> None)
      | Some s when is_unselected s -> go (idx + 1) selected (navy_count + 1)
      | _ -> None
  in
  go 0 None 0

let read m = classify (Array.init slot_count (read_slot m))
