(* Read from the 1080p feed with one colour probe over the whole frame; the
   daemon's blobs cut a beam into pieces along its length, which the reader
   joins again. A far beam (60 to 70 pixels, a few hundred of its pixels) is
   not read. *)

type beam = { foot_x : float; foot_y : float; height : float; width : float }

let probe_id = "sv.item_beam"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* The probe reads its ranges as OpenCV's 8-bit HSV, written 0xffHHSSVV: hue
   0..179, saturation and value 0..255. The beam's pixels are pink-red around
   hue 0, so the range wraps and is two filters: hue 169 to 179 and 0 to 6
   (the beams measure 169 to 7, median 179), saturation 40 to 115 (median 76 to
   90) and value 185 or more (median 216 to 247). The companions' red and
   orange clothes sit at hue 7 to 10 and saturation 120 and more; the player's
   pack is darker, value 179 at the median. *)
let low_red = Switch.Find_probe.filter { min = 0xff0028b9; max = 0xff0673ff }
let high_red = Switch.Find_probe.filter { min = 0xffa928b9; max = 0xffb373ff }
let min_area = 8.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~filters:[ low_red; high_red ] ~min_area ())

(* A piece is a blob 8 pixels tall or more and no wider than a streak 20 wide
   slanted 0.45 pixel across per pixel up; the minimap's fixed HUD blob (97x79)
   and the companions' wide patches are not pieces. *)
let min_piece_height = 8.
let streak_width = 20.
let max_slant = 0.45

(* The beam's brightness falls along it, so the daemon's 4-connected blobs cut
   it into pieces stacked along one line, both hue filters over the same
   stretch. Two pieces join when their columns overlap or come within 6 pixels
   and their rows overlap or leave a gap of 20 or less. *)
let join_columns = 6.
let join_gap = 20.

(* A beam is 80 pixels tall or more, has 1000 of the beam's pixels or more, is
   7 to 30 pixels wide on average (its pixels over its height) and no wider
   than a 30-pixel streak at the steepest slant. The nearest beams read 83 to
   556 tall with 1073 pixels or more, 7.8 to 26.6 wide. *)
let min_height = 80.
let min_pixels = 1000.
let min_mean_width = 7.
let max_mean_width = 30.
let beam_width = 30.
let half = 0.5

(* The frame's width: a beam the frame's side cuts is not read (a sliver at the
   right edge of L7 is all of one). *)
let frame_width = 1920.

let is_piece (b : Wire.Blob_find.blob) =
  b.h >= min_piece_height && b.w <= streak_width +. (max_slant *. b.h)

let joins (a : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  let columns = Float.min (a.x +. a.w) (b.x +. b.w) -. Float.max a.x b.x in
  let gap = Float.max a.y b.y -. Float.min (a.y +. a.h) (b.y +. b.h) in
  columns >= -.join_columns && gap <= join_gap

let touches group piece = List.exists (joins piece) group

(* Adds one piece to the groups: it and every group it joins become one. *)
let add groups piece =
  let joined, apart = List.partition (fun g -> touches g piece) groups in
  (piece :: List.concat joined) :: apart

let groups pieces = List.fold_left add [] pieces

type extent = { left : float; top : float; right : float; bottom : float }

let widen e (p : Wire.Blob_find.blob) =
  {
    left = Float.min e.left p.x;
    top = Float.min e.top p.y;
    right = Float.max e.right (p.x +. p.w);
    bottom = Float.max e.bottom (p.y +. p.h);
  }

let extent_of (first : Wire.Blob_find.blob) rest =
  List.fold_left widen
    {
      left = first.x;
      top = first.y;
      right = first.x +. first.w;
      bottom = first.y +. first.h;
    }
    rest

let pixels g =
  List.fold_left
    (fun sum (p : Wire.Blob_find.blob) -> sum +. (p.fill *. p.w *. p.h))
    0. g

let bottom (p : Wire.Blob_find.blob) = p.y +. p.h

(* The lowest piece's middle: the item lies under the beam's foot. *)
let foot_x (first : Wire.Blob_find.blob) rest =
  let lowest =
    List.fold_left
      (fun (l : Wire.Blob_find.blob) p -> if bottom p > bottom l then p else l)
      first rest
  in
  lowest.x +. (lowest.w *. half)

let inside e = e.left > 0. && e.right < frame_width

let is_beam ~height ~width ~pixels =
  let mean = pixels /. height in
  height >= min_height && pixels >= min_pixels && mean >= min_mean_width
  && mean <= max_mean_width
  && width <= beam_width +. (max_slant *. height)

let beam_of = function
  | [] -> None
  | first :: rest as g ->
      let e = extent_of first rest in
      let height = e.bottom -. e.top and width = e.right -. e.left in
      if inside e && is_beam ~height ~width ~pixels:(pixels g) then
        Some { foot_x = foot_x first rest; foot_y = e.bottom; height; width }
      else None

let beams m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_piece |> groups |> List.filter_map beam_of
  |> List.sort (fun a b -> compare b.height a.height)
