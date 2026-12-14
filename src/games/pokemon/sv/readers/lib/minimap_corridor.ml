(* GamePilot's own. The rows are a 640x360 frame's rows (every 3rd 1080p row),
   so the run thresholds below hold at either size: 4 px (640 wide) runs, gaps
   of 1 px bridged, 35 rows each side, 4 skipped at the arrow, the line fitted
   on the 20 nearest. *)

open Wire.Line_shares

type t = { offset_px : float; half_width_px : float }

let ratio t = t.offset_px /. t.half_width_px
let id k = Printf.sprintf "sv.minimap_corridor.%d" k
let centre_x, centre_y = Minimap_gym_icon.centre

(* The band is about (180, 205, 87) and the ground (190, 148, 105): green over
   red by 5 parts them midway, clear of the camera's yellow cone over the ground
   (green under red by 20 to 30), which the prototype's hue mask counted as band.
   Red over blue by 40 keeps out the menus' greens, whose blue is above red. *)
let green =
  [
    { weights = (-1, 1, 0); op = Greater_equal; value = 5 };
    { weights = (0, 1, -1); op = Greater_equal; value = 50 };
    { weights = (1, 0, -1); op = Greater_equal; value = 40 };
    { weights = (0, 1, 0); op = Greater_equal; value = 110 };
  ]

let row_step = 3
let rows_each_side = 35
let arrow_rows = 4
let near_rows = 20
let min_near = 5
let min_rows = 8
let half_box_w = 162
let box_left = int_of_float centre_x - half_box_w
let box_w = 2 * half_box_w
let min_run_px = 12.
let max_gap_px = 6.
let lit_share = 0.5

let ks =
  List.init ((2 * rows_each_side) + 1) (fun i -> i - rows_each_side)
  |> List.filter (fun k -> abs k > arrow_rows)

let row_box k : Switch.Native_box.t =
  { x = box_left; y = int_of_float centre_y + (row_step * k); w = box_w; h = 1 }

let row_probe ~picture k =
  match Switch.Native_box.probe_box ~picture (row_box k) with
  | Some box ->
      Result.to_list
        (Wire.line_shares_probe ~id:(id k) ~box ~delivery:Every ~test:green)
  | None -> []

let probes ~picture = List.concat_map (row_probe ~picture) ks

type run = { first : int; last : int; count : int }

(* The lit columns' runs, left to right, a gap of [max_gap_px] or less bridged. *)
let runs ~px columns =
  let add acc i =
    match acc with
    | r :: rest when float_of_int (i - r.last) *. px <= max_gap_px ->
        { r with last = i; count = r.count + 1 } :: rest
    | _ -> { first = i; last = i; count = 1 } :: acc
  in
  let step (acc, i) share =
    ((if share < lit_share then acc else add acc i), i + 1)
  in
  List.rev (fst (List.fold_left step ([], 0) columns))

(* A run's middle in 1080p pixels: column [c]'s pixel centre is
   [box_left + (c + 0.5) px - 0.5]. *)
let middle ~px r =
  float_of_int box_left
  +. (((float_of_int (r.first + r.last) /. 2.) +. 0.5) *. px)
  -. 0.5

type row = { k : int; mid : float; half : float }

(* The run nearest the centre (the first of equals), when wide enough. *)
let row_of k columns =
  let px = float_of_int box_w /. float_of_int (List.length columns) in
  let nearer best r =
    match best with
    | Some b
      when Float.abs (middle ~px b -. centre_x)
           <= Float.abs (middle ~px r -. centre_x) ->
        best
    | _ -> Some r
  in
  match List.fold_left nearer None (runs ~px columns) with
  | Some r when float_of_int r.count *. px >= min_run_px ->
      Some
        {
          k;
          mid = middle ~px r;
          half = float_of_int (r.last - r.first) *. px /. 2.;
        }
  | _ -> None

let read_row m k =
  match Effects.probe m (id k) with
  | Some (Wire.Line_shares { columns = _ :: _ as columns; _ }) ->
      row_of k columns
  | _ -> None

let mean xs = List.fold_left ( +. ) 0. xs /. float_of_int (List.length xs)

(* Least squares [mid = a k + b]; [b] is the centre line at the player's row. *)
let centre_line rows =
  let ks = List.map (fun r -> float_of_int r.k) rows in
  let mk = mean ks and mm = mean (List.map (fun r -> r.mid) rows) in
  let sxy, sxx =
    List.fold_left
      (fun (sxy, sxx) r ->
        let dk = float_of_int r.k -. mk in
        (sxy +. (dk *. (r.mid -. mm)), sxx +. (dk *. dk)))
      (0., 0.) rows
  in
  let a = if sxx = 0. then 0. else sxy /. sxx in
  mm -. (a *. mk)

let median xs =
  let a = Array.of_list (List.sort Float.compare xs) in
  let n = Array.length a in
  if n mod 2 = 1 then a.(n / 2) else (a.((n / 2) - 1) +. a.(n / 2)) /. 2.

let rows_of m = List.filter_map (read_row m) ks
let rows_read m = List.length (rows_of m)

let read m =
  let rows = rows_of m in
  if List.length rows < min_rows then None
  else
    let near = List.filter (fun r -> abs r.k <= near_rows) rows in
    let fit = if List.length near < min_near then rows else near in
    Some
      {
        offset_px = centre_x -. centre_line fit;
        half_width_px = median (List.map (fun r -> r.half) fit);
      }
