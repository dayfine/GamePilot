type gray = { width : int; height : int; pixels : string }

let probe ~picture ~id area =
  match Switch.Native_box.probe_box ~picture area with
  | Some box -> [ Wire.gray_pixels_probe ~id ~box ~delivery:Every ]
  | None -> []

let gray m id =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels })
    when width > 0 && height > 0 && String.length pixels = width * height ->
      Some { width; height; pixels }
  | _ -> None

(* A binary image: [ink.(y * w + x)]. *)
type mask = { w : int; h : int; ink : bool array }

type number_limits = {
  low_percentile : float;
  min_contrast : int;
  share_of_tallest : float;
  min_height : int;
  max_height : int;
  max_digits : int;
}

let number_limits =
  {
    low_percentile = 0.2;
    min_contrast = 60;
    share_of_tallest = 0.6;
    min_height = 16;
    max_height = 34;
    max_digits = 4;
  }

type shape_limits = {
  hole_share : float;
  hole_pixels : int;
  four_cross : float;
  four_top : float;
  four_bottom : float;
  zero_balance : float;
  hole_offset : float;
  one_aspect : float;
  one_stem : float;
  one_stem_from : float;
  one_stem_to : float;
  one_stem_aspect : float;
  seven_top : float;
  seven_bottom : float;
  seven_low : float;
  two_bottom : float;
  two_low : float;
  five_high : float;
  three_high : float;
  three_low : float;
}

let limits =
  {
    hole_share = 0.01;
    hole_pixels = 3;
    four_cross = 0.9;
    four_top = 0.5;
    four_bottom = 0.35;
    zero_balance = 0.1;
    hole_offset = 0.15;
    one_aspect = 0.48;
    one_stem = 0.97;
    one_stem_from = 0.35;
    one_stem_to = 0.65;
    one_stem_aspect = 0.62;
    seven_top = 0.85;
    seven_bottom = 0.55;
    seven_low = 0.55;
    two_bottom = 0.85;
    two_low = 0.54;
    five_high = 0.42;
    three_high = 0.45;
    three_low = 0.5;
  }

(* Row bands as fractions of the height: the top and bottom rows, the upper
   and lower bowls, and where a 4's crossbar lies. *)
type band = { from : float; until : float }

let top = { from = 0.; until = 0.12 }
let bottom = { from = 0.88; until = 1. }
let high = { from = 0.2; until = 0.35 }
let low = { from = 0.62; until = 0.8 }
let crossbar = { from = 0.55; until = 0.85 }
let at m x y = m.ink.((y * m.w) + x)

open Switch.Ink_blobs

(* The holes' top and bottom rows (bottom exclusive), from the mask padded by
   a pixel of background: background blobs that do not reach the padding. *)
let holes m =
  let w = m.w + 2 and h = m.h + 2 in
  let background x y =
    x = 0 || y = 0 || x = w - 1 || y = h - 1 || not (at m (x - 1) (y - 1))
  in
  let min_area =
    max limits.hole_pixels
      (int_of_float (limits.hole_share *. float_of_int (m.w * m.h)))
  in
  components ~w ~h ~want:background ~steps:neighbours4
  |> List.filter_map (fun pts ->
         let e = extent pts in
         if e.x0 = 0 || e.y0 = 0 || e.x1 = w - 1 || e.y1 = h - 1 then None
         else if List.length pts < min_area then None
         else Some (e.y0 - 1, e.y1))

let rows m b =
  let first = int_of_float (b.from *. float_of_int m.h) in
  let last = max (first + 1) (int_of_float (b.until *. float_of_int m.h)) in
  (first, min last m.h)

(* The band's ink: the share of columns inked in it, and where its ink
   centres across the width (0 to 1; -1 with none). *)
let band_ink m b =
  let first, last = rows m b in
  let columns = ref 0 and sum = ref 0 and count = ref 0 in
  for x = 0 to m.w - 1 do
    let inked = ref false in
    for y = first to last - 1 do
      if at m x y then (
        inked := true;
        sum := !sum + x;
        incr count)
    done;
    if !inked then incr columns
  done;
  let centre =
    if !count = 0 then -1.
    else ((float_of_int !sum /. float_of_int !count) +. 0.5) /. float_of_int m.w
  in
  (float_of_int !columns /. float_of_int m.w, centre)

let row_share m y =
  let n = ref 0 in
  for x = 0 to m.w - 1 do
    if at m x y then incr n
  done;
  float_of_int !n /. float_of_int m.w

let column_share m x =
  let n = ref 0 in
  for y = 0 to m.h - 1 do
    if at m x y then incr n
  done;
  float_of_int !n /. float_of_int m.h

let widest_row m b =
  let first, last = rows m b in
  List.fold_left
    (fun best y -> Float.max best (row_share m y))
    0.
    (List.init (max 0 (last - first)) (fun i -> first + i))

(* The fullest column's share and its place across the width (0 to 1). *)
let stem m =
  List.fold_left
    (fun (share, place) x ->
      let s = column_share m x in
      if s > share then (s, (float_of_int x +. 0.5) /. float_of_int m.w)
      else (share, place))
    (0., 0.) (List.init m.w Fun.id)

let one_hole m (top_row, bottom_row) =
  let above = float_of_int top_row /. float_of_int m.h in
  let below = 1. -. (float_of_int bottom_row /. float_of_int m.h) in
  if Float.abs (above -. below) <= limits.zero_balance then Some 0
  else if above >= below +. limits.hole_offset then Some 6
  else if below >= above +. limits.hole_offset then Some 9
  else None

let is_one m =
  let aspect = float_of_int m.w /. float_of_int m.h in
  let share, place = stem m in
  aspect <= limits.one_aspect
  || share >= limits.one_stem
     && place >= limits.one_stem_from
     && place <= limits.one_stem_to
     && aspect <= limits.one_stem_aspect

let open_shape m =
  let top_fill, _ = band_ink m top and bottom_fill, _ = band_ink m bottom in
  let _, high_centre = band_ink m high and _, low_centre = band_ink m low in
  if is_one m then Some 1
  else if
    top_fill >= limits.seven_top
    && bottom_fill <= limits.seven_bottom
    && low_centre < limits.seven_low
  then Some 7
  else if bottom_fill >= limits.two_bottom && low_centre < limits.two_low then
    Some 2
  else if high_centre < limits.five_high then Some 5
  else if high_centre > limits.three_high && low_centre > limits.three_low then
    Some 3
  else None

let is_four m =
  let top_fill, _ = band_ink m top and bottom_fill, _ = band_ink m bottom in
  widest_row m crossbar >= limits.four_cross
  && top_fill <= limits.four_top
  && bottom_fill <= limits.four_bottom

let digit m =
  match holes m with
  | _ :: _ :: _ -> Some 8
  | _ when is_four m -> Some 4
  | [ hole ] -> one_hole m hole
  | [] -> open_shape m

let mask_of pts =
  let e = extent pts in
  let w = e.x1 - e.x0 + 1 and h = e.y1 - e.y0 + 1 in
  let ink = Array.make (w * h) false in
  List.iter (fun (x, y) -> ink.(((y - e.y0) * w) + x - e.x0) <- true) pts;
  (e, { w; h; ink })

let threshold g =
  let n = String.length g.pixels in
  let values = Array.init n (fun i -> Char.code g.pixels.[i]) in
  Array.sort compare values;
  let lo =
    values.(int_of_float (number_limits.low_percentile *. float_of_int (n - 1)))
  in
  let hi = values.(n - 1) in
  if hi - lo < number_limits.min_contrast then None else Some ((lo + hi + 1) / 2)

let blob_masks g cut =
  let ink x y = Char.code g.pixels.[(y * g.width) + x] >= cut in
  List.map mask_of
    (components ~w:g.width ~h:g.height ~want:ink ~steps:neighbours8)

(* The digit blobs, left to right, as masks; [None] when one is cut by the
   box's edge or not a digit's height. *)
let glyphs g cut =
  let blobs = blob_masks g cut in
  let tallest = List.fold_left (fun t (_, m) -> max t m.h) 0 blobs in
  let tall =
    List.filter
      (fun (_, m) ->
        float_of_int m.h
        >= number_limits.share_of_tallest *. float_of_int tallest)
      blobs
  in
  let fits (e, m) =
    e.x0 > 0
    && e.x1 < g.width - 1
    && m.h >= number_limits.min_height
    && m.h <= number_limits.max_height
  in
  if List.for_all fits tall then
    Some
      (List.map snd (List.sort (fun (a, _) (b, _) -> compare a.x0 b.x0) tall))
  else None

let base = 10

let of_digits ds =
  List.fold_left
    (fun acc d ->
      Option.bind acc (fun n -> Option.map (fun d -> (n * base) + d) d))
    (Some 0) ds

let number g =
  match Option.bind (threshold g) (glyphs g) with
  | Some masks when masks <> [] && List.length masks <= number_limits.max_digits
    ->
      of_digits (List.map digit masks)
  | _ -> None

let read m id = Option.bind (gray m id) number

type glyph = { right : int; top : int; bottom : int; digit : int option }

let fits g ((e : extent), m) =
  e.x0 > 0 && e.x1 < g.width - 1 && m.h <= number_limits.max_height

let glyph g ((e : extent), m) =
  let digit = if fits g (e, m) then digit m else None in
  { right = e.x1; top = e.y0; bottom = e.y1; digit }

(* Every blob a digit's least height or taller, right to left; a blob cut by
   the box's edge or too tall reads no digit. *)
let blobs_right_to_left g =
  let tall (_, m) = m.h >= number_limits.min_height in
  Option.fold ~none:[]
    ~some:(fun cut ->
      List.map (glyph g) (List.filter tall (blob_masks g cut))
      |> List.sort (fun a b -> compare b.right a.right))
    (threshold g)
