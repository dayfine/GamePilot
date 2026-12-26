type blob = Wire.Blob_find.blob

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

let is_red (b : blob) =
  b.filter = Standout_colours.red || b.filter = Standout_colours.pink

let on_pack (b : blob) =
  let x = middle_x b and y = middle_y b in
  is_red b && x > place.left && x < place.right && y > place.top
  && y < place.bottom && b.w < size.largest_side && b.h < size.largest_side
  && Standout_shapes.pixels b > size.min_pixels

let larger a b =
  if Standout_shapes.pixels b > Standout_shapes.pixels a then b else a

let across (pieces : blob list) =
  let first = List.fold_left (fun x (b : blob) -> Float.min x b.x) infinity
  and last = List.fold_left (fun x (b : blob) -> Float.max x (b.x +. b.w)) 0. in
  last pieces -. first pieces

let width m =
  match List.filter on_pack (Standout_pokemon.blobs m) with
  | [] -> None
  | first :: rest as all ->
      let main = List.fold_left larger first rest in
      let near b =
        Float.abs (middle_x b -. middle_x main) < reach.aside
        && Float.abs (middle_y b -. middle_y main) < reach.up_or_down
      in
      Some (across (List.filter near all))
