type layout = {
  id_prefix : string;
  slot_count : int;
  box_x : int;
  box_w : int;
  box_h : int;
  row_top_0 : int;
  row_pitch : int;
  navy_stddev_max : float;
  min_navy : int;
  require_all_rows : bool;
  require_slot_0 : bool;
}

let id_of layout slot = Printf.sprintf "%s.%d" layout.id_prefix slot

let slot_box layout slot : Switch.Native_box.t =
  {
    x = layout.box_x;
    y = layout.row_top_0 + (slot * layout.row_pitch);
    w = layout.box_w;
    h = layout.box_h;
  }

let probes layout ~picture =
  List.init layout.slot_count (fun slot ->
      Switch.Box_color.probe ~picture ~id:(id_of layout slot)
        (slot_box layout slot))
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

let is_unselected layout (s : Switch.Solid_color.stats) =
  s.mean.r <= navy_r_max && s.mean.g <= navy_g_max && s.mean.b >= navy_b_min
  && s.mean.b <= navy_b_max
  && Switch.Solid_color.sum s.stddev <= layout.navy_stddev_max

let is_row layout = function
  | Some s -> is_selected s || is_unselected layout s
  | None -> false

let scan layout slots =
  let rec go idx selected navy =
    if idx >= layout.slot_count then
      if navy >= layout.min_navy then selected else None
    else
      match slots.(idx) with
      | Some s when is_selected s -> (
          match selected with
          | None -> go (idx + 1) (Some idx) navy
          | Some _ -> None)
      | Some s when is_unselected layout s -> go (idx + 1) selected (navy + 1)
      | _ when layout.require_all_rows -> None
      | _ -> go (idx + 1) selected navy
  in
  go 0 None 0

let read layout m =
  let slots =
    Array.init layout.slot_count (fun slot ->
        Switch.Solid_color.stats m (id_of layout slot))
  in
  if layout.require_slot_0 && not (is_row layout slots.(0)) then None
  else scan layout slots
