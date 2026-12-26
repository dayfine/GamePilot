type blob = Wire.Blob_find.blob
type across_and_top = { across : float; top_row : float }

(* Where the middle of the pack is in every stride, at every tilt of the
   camera. *)
let place : Standout_shapes.box =
  { left = 890.; right = 1030.; top = 480.; bottom = 1000. }

(* A person close by is larger, a flower smaller. *)
type size = { largest_side : float; min_pixels : float }

let size = { largest_side = 200.; min_pixels = 150. }

(* The pack's straps cut it into pieces, this near its largest. *)
type reach = { aside : float; up_or_down : float }

let reach = { aside = 40.; up_or_down = 60. }
let middle_x (b : blob) = b.x +. (b.w /. 2.)
let middle_y (b : blob) = b.y +. (b.h /. 2.)
let pixels = Standout_shapes.pixels
let is_red = Standout_colours.(among [ Red; Pink ])

let on_pack (b : blob) =
  let x = middle_x b and y = middle_y b in
  is_red b && x > place.left && x < place.right && y > place.top
  && y < place.bottom && b.w < size.largest_side && b.h < size.largest_side
  && pixels b > size.min_pixels

let larger a b = if pixels b > pixels a then b else a

let measured (pieces : blob list) =
  let first = List.fold_left (fun x (b : blob) -> Float.min x b.x) infinity
  and last = List.fold_left (fun x (b : blob) -> Float.max x (b.x +. b.w)) 0.
  and highest = List.fold_left (fun y (b : blob) -> Float.min y b.y) infinity in
  { across = last pieces -. first pieces; top_row = highest pieces }

let find blobs =
  match List.filter on_pack blobs with
  | [] -> None
  | first :: rest as all ->
      let main = List.fold_left larger first rest in
      let near b =
        Float.abs (middle_x b -. middle_x main) < reach.aside
        && Float.abs (middle_y b -. middle_y main) < reach.up_or_down
      in
      Some (measured (List.filter near all))
