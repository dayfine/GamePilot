type reading = {
  left : float;
  centre : float;
  right : float;
  left_hazard : bool;
  right_hazard : bool;
  player_anchor : float;
}

(* Lower-half 1920x1080 sectors avoiding minimap symmetrically, plus y=26..59%
   lookahead HSV sectors. *)
let boxes : (string * Switch.Native_box.t) list =
  [
    ("left_hi", { x = 75; y = 555; w = 645; h = 129 });
    ("left_lo", { x = 435; y = 684; w = 285; h = 291 });
    ("centre", { x = 720; y = 555; w = 480; h = 420 });
    ("right_hi", { x = 1200; y = 555; w = 645; h = 129 });
    ("right_lo", { x = 1200; y = 684; w = 285; h = 291 });
  ]

let ahead_boxes : (string * Switch.Native_box.t) list =
  [
    ("ahead_left", { x = 0; y = 281; w = 672; h = 356 });
    ("ahead_centre", { x = 672; y = 281; w = 576; h = 356 });
    ("ahead_right", { x = 1248; y = 281; w = 672; h = 356 });
  ]

let box_area tbl name =
  let b = List.assoc name tbl in
  float_of_int (b.Switch.Native_box.w * b.h)

let side_area = box_area boxes "left_hi" +. box_area boxes "left_lo"
let centre_area = box_area boxes "centre"
let ahead_side_area = box_area ahead_boxes "ahead_left"
let ahead_centre_area = box_area ahead_boxes "ahead_centre"

(* Disjoint OpenCV 8-bit HSV ranges (0xffHHSSVV): sunlit/shaded grass, tan trail,
   and bright stone (excluding shaded blue-gray boulders/cliffs/water). Dark cave
   rock measures hue 91 to 102, value 36 to 116 (cave-wall-ahead); grass to hue
   95 from value 38 took in its greenest quarter. Hue 90 and value 70 are both
   needed: a colour shift moves rock past either one alone. *)
let grass_trail_filters =
  List.map Switch.Find_probe.filter
    [
      { min = 0xff2a2355; max = 0xff48aaff };
      { min = 0xff493746; max = 0xff5ae691 };
      { min = 0xff0c0c78; max = 0xff263ade };
    ]

let walkable_filters =
  grass_trail_filters
  @ [ Switch.Find_probe.filter { min = 0xff600f78; max = 0xff724be1 } ]

let min_area = 16.
let hazard_walk = 0.35
let open_walk = 0.45
let probe_id name = "sv.walkable_ground." ^ name
let anchor_box : Switch.Native_box.t = { x = 780; y = 630; w = 360; h = 360 }
let anchor_area = float_of_int (anchor_box.w * anchor_box.h)

(* Full-width y=16%..88% band at 1/16 scale (~120x49 = 5880 bytes) for
   shadow-invariant texture + connected-to-feet lookahead corridor detection. *)
let gray_box : Switch.Native_box.t = { x = 0; y = 173; w = 1920; h = 778 }

type grid_cfg = {
  scale : float;
  flat_tex_max : float;
  min_gray_v : int;
  half_grad : float;
  box_radius : int;
  min_hsv_floor : float;
  top_mask_rows : int;
  minimap_x : float;
  minimap_y : float;
  seed_y0 : float;
  seed_y1 : float;
  seed_x0 : float;
  seed_x1 : float;
  ahead_y0 : float;
  ahead_y1 : float;
  left_end : float;
  right_start : float;
  min_grid_side : int;
}

let gcfg =
  {
    scale = 0.0625;
    flat_tex_max = 17.5;
    min_gray_v = 30;
    half_grad = 0.5;
    box_radius = 2;
    min_hsv_floor = 0.08;
    top_mask_rows = 2;
    minimap_x = 0.78;
    minimap_y = 0.68;
    seed_y0 = 0.74;
    seed_y1 = 0.96;
    seed_x0 = 0.36;
    seed_x1 = 0.64;
    ahead_y0 = 0.14;
    ahead_y1 = 0.60;
    left_end = 0.35;
    right_start = 0.65;
    min_grid_side = 8;
  }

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
        Wire.scaled_gray_pixels_probe ~scale:gcfg.scale ~id:(probe_id "gray")
          ~box ~delivery:Wire.Latest
      with
      | Ok p -> [ p ]
      | Error _ -> [])

let box_probes ~picture params tbl =
  List.concat_map
    (fun (name, box) ->
      Switch.Find_probe.probe ~picture ~id:(probe_id name) box params)
    tbl

let hsv_params filters = Wire.Blob_find.params ~hsv:true ~filters ~min_area ()

let probes ~picture =
  box_probes ~picture (hsv_params walkable_filters) boxes
  @ box_probes ~picture (hsv_params grass_trail_filters) ahead_boxes
  @ Switch.Find_probe.probe ~picture ~id:(probe_id "player_anchor") anchor_box
      (hsv_params anchor_filters)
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
let frac_int n f = int_of_float (float_of_int n *. f)

let grad_at pixels width height x y =
  if x >= width - 1 || y >= height - 1 then 0.
  else
    let c = pixel_at pixels width x y in
    let dx = abs (pixel_at pixels width (x + 1) y - c) in
    let dy = abs (pixel_at pixels width x (y + 1) - c) in
    float_of_int (dx + dy) *. gcfg.half_grad

let build_grad_integral pixels width height =
  let iw = width + 1 in
  let integral = Array.make (iw * (height + 1)) 0. in
  for y = 0 to height - 1 do
    let row_sum = ref 0. in
    for x = 0 to width - 1 do
      row_sum := !row_sum +. grad_at pixels width height x y;
      integral.(((y + 1) * iw) + x + 1) <-
        !row_sum +. integral.((y * iw) + x + 1)
    done
  done;
  integral

let box_mean integral width height x y =
  let iw = width + 1 in
  let x0 = max 0 (x - gcfg.box_radius) and y0 = max 0 (y - gcfg.box_radius) in
  let x1 = min (width - 1) (x + gcfg.box_radius)
  and y1 = min (height - 1) (y + gcfg.box_radius) in
  let s =
    integral.(((y1 + 1) * iw) + x1 + 1)
    -. integral.((y0 * iw) + x1 + 1)
    -. integral.(((y1 + 1) * iw) + x0)
    +. integral.((y0 * iw) + x0)
  in
  s /. float_of_int ((x1 - x0 + 1) * (y1 - y0 + 1))

let build_flat_mask pixels width height =
  let integral = build_grad_integral pixels width height in
  let mm_x = frac_int width gcfg.minimap_x
  and mm_y = frac_int height gcfg.minimap_y in
  let flat = Array.make (width * height) false in
  for y = gcfg.top_mask_rows to height - 1 do
    for x = 0 to width - 1 do
      let ok_pos = not (x >= mm_x && y >= mm_y) in
      if ok_pos && pixel_at pixels width x y >= gcfg.min_gray_v then
        flat.((y * width) + x) <-
          box_mean integral width height x y < gcfg.flat_tex_max
    done
  done;
  flat

let try_push flat visited queue tail idx =
  if flat.(idx) && not visited.(idx) then (
    visited.(idx) <- true;
    queue.(!tail) <- idx;
    incr tail)

let seed_feet flat visited queue tail width height =
  let y0 = frac_int height gcfg.seed_y0
  and y1 = min (height - 1) (frac_int height gcfg.seed_y1) in
  let x0 = frac_int width gcfg.seed_x0
  and x1 = min (width - 1) (frac_int width gcfg.seed_x1) in
  for y = y0 to y1 do
    for x = x0 to x1 do
      try_push flat visited queue tail ((y * width) + x)
    done
  done

let flood_from_feet flat width height =
  let n = width * height in
  let visited = Array.make n false in
  let queue = Array.make n 0 in
  let head = ref 0 and tail = ref 0 in
  seed_feet flat visited queue tail width height;
  while !head < !tail do
    let idx = queue.(!head) in
    incr head;
    let x = idx mod width and y = idx / width in
    if x > 0 then try_push flat visited queue tail (idx - 1);
    if x < width - 1 then try_push flat visited queue tail (idx + 1);
    if y > 0 then try_push flat visited queue tail (idx - width);
    if y < height - 1 then try_push flat visited queue tail (idx + width)
  done;
  visited

let band_share comp width y0 y1 x0 x1 =
  let hits = ref 0 and total = ref 0 in
  for y = y0 to y1 - 1 do
    for x = x0 to x1 - 1 do
      if comp.((y * width) + x) then incr hits;
      incr total
    done
  done;
  if !total = 0 then 0. else float_of_int !hits /. float_of_int !total

let lookahead_from_gray pixels width height =
  if
    width < gcfg.min_grid_side
    || height < gcfg.min_grid_side
    || String.length pixels < width * height
  then None
  else
    let flat = build_flat_mask pixels width height in
    let comp = flood_from_feet flat width height in
    let y0 = frac_int height gcfg.ahead_y0
    and y1 = frac_int height gcfg.ahead_y1 in
    let c1 = frac_int width gcfg.left_end
    and c2 = frac_int width gcfg.right_start in
    Some
      ( band_share comp width y0 y1 0 c1,
        band_share comp width y0 y1 c1 c2,
        band_share comp width y0 y1 c2 width )

let hsv_shares m =
  let left =
    Float.min 1. ((pixels m "left_hi" +. pixels m "left_lo") /. side_area)
  in
  let centre = Float.min 1. (pixels m "centre" /. centre_area) in
  let right =
    Float.min 1. ((pixels m "right_hi" +. pixels m "right_lo") /. side_area)
  in
  (left, centre, right)

let intersect_ahead (m : Effects.measurements) (gl, gc, gr) =
  let has name = List.mem_assoc (probe_id name) m.probes in
  if has "ahead_left" || has "ahead_centre" || has "ahead_right" then
    let al = Float.min 1. (pixels m "ahead_left" /. ahead_side_area) in
    let ac = Float.min 1. (pixels m "ahead_centre" /. ahead_centre_area) in
    let ar = Float.min 1. (pixels m "ahead_right" /. ahead_side_area) in
    (Float.min gl al, Float.min gc ac, Float.min gr ar)
  else (gl, gc, gr)

let corridor_shares (m : Effects.measurements) (hl, hc, hr) =
  match List.assoc_opt (probe_id "gray") m.probes with
  | Some (Wire.Gray_pixels { width; height; pixels }) -> (
      if hl +. hc +. hr < gcfg.min_hsv_floor then (0., 0., 0.)
      else
        match lookahead_from_gray pixels width height with
        | Some gray_lr -> intersect_ahead m gray_lr
        | None -> (hl, hc, hr))
  | _ -> (hl, hc, hr)

let read m =
  let left, centre, right = corridor_shares m (hsv_shares m) in
  let left_hazard = left < hazard_walk && right >= open_walk in
  let right_hazard = right < hazard_walk && left >= open_walk in
  let player_anchor = read_anchor m in
  { left; centre; right; left_hazard; right_hazard; player_anchor }
