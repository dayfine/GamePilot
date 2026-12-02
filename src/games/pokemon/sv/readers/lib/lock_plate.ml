type pill = { x : float; y : float; w : float; h : float }

let pill_id = "sv.lock_plate.pill"
let red_id = "sv.lock_plate.mark_red"
let white_id = "sv.lock_plate.mark_white"
let upper_share = 0.75

let upper_box =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = upper_share }

(* Charcoal Lv.XX pill: R 40..90, G 45..95, B 50..105. *)
let charcoal =
  [ Switch.Find_probe.filter { min = 0xff282d32; max = 0xff5a5f69 } ]

let min_pill_area = 2000.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:pill_id upper_box
    (Wire.Blob_find.params ~filters:charcoal ~min_area:min_pill_area ())

type pill_bounds = {
  min_w : float;
  max_w : float;
  min_h : float;
  max_h : float;
  min_fill : float;
}

let pill_bounds =
  { min_w = 110.; max_w = 210.; min_h = 28.; max_h = 55.; min_fill = 0.45 }

let is_pill (b : Wire.Blob_find.blob) =
  b.w >= pill_bounds.min_w && b.w <= pill_bounds.max_w
  && b.h >= pill_bounds.min_h && b.h <= pill_bounds.max_h
  && b.fill >= pill_bounds.min_fill

let frame_center_x = float_of_int Switch.Native_box.frame_width *. 0.5
let half = 0.5

let dist_from_center (p : pill) =
  Float.abs (p.x +. (p.w *. half) -. frame_center_x)

let pill m =
  List.fold_left
    (fun best (b : Wire.Blob_find.blob) ->
      if not (is_pill b) then best
      else
        let cand = { x = b.x; y = b.y; w = b.w; h = b.h } in
        match best with
        | Some cur when dist_from_center cur <= dist_from_center cand -> best
        | _ -> Some cand)
    None
    (Switch.Find_probe.read m pill_id)

let mark_gap_x = 4
let mark_width = 52
let mark_pad_y = 4

let mark_box (p : pill) : Switch.Native_box.t =
  let x0 = int_of_float p.x + int_of_float p.w + mark_gap_x in
  let y0 = max 0 (int_of_float p.y - mark_pad_y) in
  let y1 =
    min Switch.Native_box.frame_height (int_of_float (p.y +. p.h) + mark_pad_y)
  in
  let w = min mark_width (Switch.Native_box.frame_width - x0) in
  { x = x0; y = y0; w; h = y1 - y0 }

let red_r_min = 165
let red_gb_max = 110
let white_ch_min = 210
let channel_max = 255
let red_min = (red_r_min, 0, 0)
let red_max = (channel_max, red_gb_max, red_gb_max)
let white_min = (white_ch_min, white_ch_min, white_ch_min)
let white_max = (channel_max, channel_max, channel_max)

let color_probe ~picture ~id ~min ~max box =
  match Switch.Native_box.probe_box ~picture box with
  | None -> []
  | Some b -> [ Wire.color_count_probe ~id ~box:b ~delivery:Every ~min ~max ]

let mark_probes ~picture p =
  let box = mark_box p in
  if box.w <= 0 || box.h <= 0 then []
  else
    color_probe ~picture ~id:red_id ~min:red_min ~max:red_max box
    @ color_probe ~picture ~id:white_id ~min:white_min ~max:white_max box

let min_mark_fraction = 0.02

let read_fraction (m : Effects.measurements) id =
  match List.assoc_opt id m.probes with
  | Some (Wire.Color_count { fraction; _ }) -> Some fraction
  | _ -> None

let caught m =
  match (read_fraction m red_id, read_fraction m white_id) with
  | Some r, Some w -> Some (r >= min_mark_fraction && w >= min_mark_fraction)
  | _ -> None
