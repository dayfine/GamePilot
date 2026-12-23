type reading = {
  left : float;
  centre : float;
  right : float;
  left_hazard : bool;
  right_hazard : bool;
  player_anchor : float;
}

(* Lower-half 1920x1080 sectors avoiding the bottom-right minimap (x >= 1485,
   y >= 684) symmetrically on both left and right so L/R shares have zero
   geometric bias. Mirrors dev/sv/eval_ground_centering.py. *)
let hi_y = 555
let hi_h = 129
let lo_y = 684
let lo_h = 291
let hi_w = 645
let lo_w = 285
let centre_w = 480
let centre_h = hi_h + lo_h
let side_area = float_of_int ((hi_w * hi_h) + (lo_w * lo_h))
let centre_area = float_of_int (centre_w * centre_h)

let boxes : (string * Switch.Native_box.t) list =
  [
    ("left_hi", { x = 75; y = hi_y; w = hi_w; h = hi_h });
    ("left_lo", { x = 435; y = lo_y; w = lo_w; h = lo_h });
    ("centre", { x = 720; y = hi_y; w = centre_w; h = centre_h });
    ("right_hi", { x = 1200; y = hi_y; w = hi_w; h = hi_h });
    ("right_lo", { x = 1200; y = lo_y; w = lo_w; h = lo_h });
  ]

(* Strictly disjoint OpenCV 8-bit HSV ranges (0xffHHSSVV) for walkable Area
   Zero surfaces so core.find@1 never double-counts pixels across filters:
   - sunlit grass: H 42..72, S 35..170, V 85..255
   - shaded grass: H 73..95, S 55..230, V 38..145
   - tan trail:    H 12..38, S 12..58,  V 120..222
   - bright stone: H 96..114, S 15..75, V 120..225
     (excludes shaded blue-gray vertical cliff/rock walls: S 150..210, V 65..100) *)
let walkable_filters =
  List.map Switch.Find_probe.filter
    [
      { min = 0xff2a2355; max = 0xff48aaff };
      { min = 0xff493726; max = 0xff5fe691 };
      { min = 0xff0c0c78; max = 0xff263ade };
      { min = 0xff600f78; max = 0xff724be1 };
    ]

let min_area = 16.
let hazard_walk = 0.35
let open_walk = 0.45
let probe_id name = "sv.walkable_ground." ^ name
let anchor_box : Switch.Native_box.t = { x = 780; y = 630; w = 360; h = 360 }
let anchor_area = float_of_int (anchor_box.w * anchor_box.h)

let gray_box : Switch.Native_box.t =
  { x = 75; y = hi_y; w = 1770; h = centre_h }

let gray_scale = 0.0625
let rough_smooth_tex = 15.
let rough_rock_tex = 30.
let half_grad = 0.5
let third = 3

(* Player red backpack in OpenCV 8-bit HSV (H 0..10 or 170..180, S >= 95, V >= 60). *)
let anchor_filters =
  List.map Switch.Find_probe.filter
    [
      { min = 0xff005f3c; max = 0xff0affff };
      { min = 0xffaa5f3c; max = 0xffb4ffff };
    ]

let gray_probe ~picture =
  match Switch.Native_box.probe_box ~picture gray_box with
  | None -> []
  | Some box -> (
      match
        Wire.scaled_gray_pixels_probe ~scale:gray_scale ~id:(probe_id "gray")
          ~box ~delivery:Wire.Latest
      with
      | Ok p -> [ p ]
      | Error _ -> [])

let probes ~picture =
  let params =
    Wire.Blob_find.params ~hsv:true ~filters:walkable_filters ~min_area ()
  in
  let anchor_params =
    Wire.Blob_find.params ~hsv:true ~filters:anchor_filters ~min_area ()
  in
  List.concat_map
    (fun (name, box) ->
      Switch.Find_probe.probe ~picture ~id:(probe_id name) box params)
    boxes
  @ Switch.Find_probe.probe ~picture ~id:(probe_id "player_anchor") anchor_box
      anchor_params
  @ gray_probe ~picture

let pixels m name =
  List.fold_left
    (fun acc (b : Wire.Blob_find.blob) -> acc +. (b.fill *. b.w *. b.h))
    0.
    (Switch.Find_probe.read m (probe_id name))

let read_anchor (m : Effects.measurements) =
  match List.assoc_opt (probe_id "player_anchor") m.probes with
  | None -> 1.
  | Some _ -> Float.min 1. (pixels m "player_anchor" /. anchor_area)

let pixel_at pixels width x y = Char.code pixels.[(y * width) + x]

let sum_gradients pixels width height lo hi =
  let sum = ref 0. and count = ref 0 in
  for y = 0 to height - 2 do
    for x = lo to hi do
      let c = pixel_at pixels width x y in
      let dx = abs (pixel_at pixels width (x + 1) y - c) in
      let dy = abs (pixel_at pixels width x (y + 1) - c) in
      sum := !sum +. (float_of_int (dx + dy) *. half_grad);
      incr count
    done
  done;
  if !count = 0 then 0. else !sum /. float_of_int !count

let sector_roughness pixels width height x0 x1 =
  if width < third || height < third || String.length pixels < width * height
  then 0.
  else sum_gradients pixels width height (max 0 x0) (min (width - 2) x1)

let smooth_factor rough =
  if rough <= rough_smooth_tex then 1.
  else if rough >= rough_rock_tex then 0.
  else
    1. -. ((rough -. rough_smooth_tex) /. (rough_rock_tex -. rough_smooth_tex))

let read_smooth_factors (m : Effects.measurements) =
  match List.assoc_opt (probe_id "gray") m.probes with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      let c1 = width / third and c2 = 2 * width / third in
      let rl = sector_roughness pixels width height 1 (c1 - 1) in
      let rc = sector_roughness pixels width height c1 (c2 - 1) in
      let rr = sector_roughness pixels width height c2 (width - 2) in
      (smooth_factor rl, smooth_factor rc, smooth_factor rr)
  | _ -> (1., 1., 1.)

let read m =
  let fl, fc, fr = read_smooth_factors m in
  let left =
    Float.min 1. ((pixels m "left_hi" +. pixels m "left_lo") /. side_area) *. fl
  in
  let centre = Float.min 1. (pixels m "centre" /. centre_area) *. fc in
  let right =
    Float.min 1. ((pixels m "right_hi" +. pixels m "right_lo") /. side_area)
    *. fr
  in
  let left_hazard = left < hazard_walk && right >= open_walk in
  let right_hazard = right < hazard_walk && left >= open_walk in
  let player_anchor = read_anchor m in
  { left; centre; right; left_hazard; right_hazard; player_anchor }
