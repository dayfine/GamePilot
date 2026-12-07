type kind = Wool | Player | Thin | Small

type blob = {
  kind : kind;
  x : float;
  y : float;
  area : float;
  radius : float;
  cut : bool;
  cut_below : bool;
}

type shape = {
  min_fill : float;
  large_area : float;
  large_min_fill : float;
  width_share : float;
  player_row_width_share : float;
  height_share : float;
}

let shape =
  {
    min_fill = 0.35;
    large_area = 12000.;
    large_min_fill = 0.25;
    width_share = 0.65;
    player_row_width_share = 0.85;
    height_share = 0.45;
  }

(* A lone Wooloo is about 37 pixels wide at row 100 and 60 at row 330. *)
type perspective = { width_at_top : float; width_per_row : float }

let perspective = { width_at_top = 27.; width_per_row = 0.1 }

let expected_width row =
  perspective.width_at_top +. (perspective.width_per_row *. row)

(* The player's shirt and legs fill rows 540 to 610 wherever the camera is. *)
type rows = { first : float; last : float }

let player_rows = { first = 530.; last = 640. }
let in_player_rows row = row >= player_rows.first && row <= player_rows.last
let probe_id = "swsh.wooloo"

(* The top strip shows the far end beyond the mat: bales, fences, the top of
   the board. *)
let top_strip = 54

let search_box : Switch.Native_box.t =
  {
    x = 0;
    y = top_strip;
    w = Switch.Native_box.frame_width;
    h = Switch.Native_box.frame_height - top_strip;
  }

(* Wool reads 213/189/195 at its 5th percentile, 239/224/229 at its median;
   grass, path, wood and hay all have a channel far below 170. *)
let wool = [ Switch.Find_probe.filter { min = 0xffb4aaaa; max = 0xffffffff } ]

(* A far Wooloo half hidden by another is about 650 pixels. *)
let min_area = 250.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:wool ~min_area ())

let frame_w = float_of_int Switch.Native_box.frame_width
let frame_h = float_of_int Switch.Native_box.frame_height
let half = 0.5

(* A box within a pixel of the frame's edge. *)
let edge = 1.

let cut_at_side (b : Wire.Blob_find.blob) =
  b.x <= edge || b.x +. b.w >= frame_w -. edge

let cut_at_bottom (b : Wire.Blob_find.blob) = b.y +. b.h >= frame_h -. edge

let min_fill (b : Wire.Blob_find.blob) =
  if b.w *. b.h *. b.fill >= shape.large_area then shape.large_min_fill
  else shape.min_fill

(* The player's shirt and legs sit in the same rows and are smaller than a
   sheep that close; the mat's pictures and lines are thin, so little of their
   box is white; the bucket at the pen's mouth is small for its depth. *)
let kind_of (b : Wire.Blob_find.blob) =
  let row = b.y +. (b.h *. half) in
  let expected = expected_width row in
  let across = if cut_at_side b then b.h else b.w in
  let share =
    if in_player_rows row then shape.player_row_width_share
    else shape.width_share
  in
  if b.fill < min_fill b then Thin
  else if
    across >= share *. expected
    && (cut_at_bottom b || b.h >= shape.height_share *. expected)
  then Wool
  else if in_player_rows row then Player
  else Small

let of_find (b : Wire.Blob_find.blob) =
  {
    kind = kind_of b;
    x = b.x +. (b.w *. half);
    y = b.y +. (b.h *. half);
    area = b.w *. b.h *. b.fill;
    radius = Float.max b.w b.h *. half;
    cut = cut_at_side b || cut_at_bottom b;
    cut_below = cut_at_bottom b && not (cut_at_side b);
  }

let read m =
  Switch.Find_probe.read m probe_id
  |> List.map of_find
  |> List.sort (fun a b -> Float.compare a.y b.y)

let wool m = List.filter (fun b -> b.kind = Wool) (read m)
let middle = frame_w *. half

let player m =
  List.fold_left
    (fun best b ->
      match best with
      | Some (p : blob)
        when Float.abs (p.x -. middle) <= Float.abs (b.x -. middle) ->
          best
      | _ when b.kind = Player -> Some b
      | _ -> best)
    None (read m)
  |> Option.map (fun b -> (b.x, b.y))
