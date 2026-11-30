type frame = { t_ms : float; image : Gray_image.t }

type settings = {
  near_ms : float;  (** reference frames start this far from the frame *)
  far_ms : float;  (** and end this far *)
  max_shift : int;  (** pixels the references are aligned over *)
  stride : int;  (** every this many pixels are compared to align them *)
  shift : int;  (** pixels a frame may sway from its aligned references *)
  max_change : int;  (** a change is kept as a byte *)
}

let settings =
  {
    near_ms = 200.;
    far_ms = 400.;
    max_shift = 4;
    stride = 2;
    shift = 1;
    max_change = 255;
  }

(* The frames 0.2 to 0.4 s before (or after) frame [i]; the frames are in
   time order, so the walk stops past the far end. *)
let references (frames : frame array) i ~before =
  let t = frames.(i).t_ms and step = if before then -1 else 1 in
  let rec walk j acc =
    if j < 0 || j >= Array.length frames then acc
    else
      let d = Float.abs (frames.(j).t_ms -. t) in
      if d > settings.far_ms then acc
      else
        walk (j + step)
          (if d >= settings.near_ms then frames.(j) :: acc else acc)
  in
  Array.of_list (walk (i + step) [])

(* Sorts the first [n] values of [a] in place: a handful of reference frames,
   for which an insertion sort beats allocating. *)
let insertion_sort a n =
  for k = 1 to n - 1 do
    let v = a.(k) in
    let j = ref (k - 1) in
    while !j >= 0 && a.(!j) > v do
      a.(!j + 1) <- a.(!j);
      decr j
    done;
    a.(!j + 1) <- v
  done

let median_at (refs : frame array) scratch p =
  let n = Array.length refs in
  for k = 0 to n - 1 do
    scratch.(k) <- Char.code (String.unsafe_get refs.(k).image.pixels p)
  done;
  insertion_sort scratch n;
  float_of_int (scratch.(n / 2) + scratch.((n - 1) / 2)) /. 2.

let median_map refs ~size =
  let scratch = Array.make (Array.length refs) 0 in
  Array.init size (median_at refs scratch)

(* The summed difference between the image and the reference shifted by
   [(dx, dy)], over every [stride]th pixel of the image's inside, [reach] in
   from each edge. *)
let shifted_cost (image : Gray_image.t) reference ~reach (dx, dy) =
  let s = settings.stride in
  let total = ref 0. in
  for row = 0 to (image.height - (2 * reach) - 1) / s do
    let y = reach + (row * s) in
    for col = 0 to (image.width - (2 * reach) - 1) / s do
      let x = reach + (col * s) in
      let v = float_of_int (Gray_image.get image x y) in
      total :=
        !total +. Float.abs (v -. reference (((y + dy) * image.width) + x + dx))
    done
  done;
  !total

let shifts reach =
  List.concat_map
    (fun dy -> List.init ((2 * reach) + 1) (fun k -> (k - reach, dy)))
    (List.init ((2 * reach) + 1) (fun k -> k - reach))

(* The shift, within [reach] on each axis, with the smallest difference; the
   unshifted reference on a tie. *)
let best_shift image reference ~reach =
  List.fold_left
    (fun (best, cost) d ->
      let c = shifted_cost image reference ~reach d in
      if c < cost then (d, c) else (best, cost))
    ((0, 0), shifted_cost image reference ~reach (0, 0))
    (shifts reach)
  |> fst

let pixel (image : Gray_image.t) p = float_of_int (Char.code image.pixels.[p])

let alignment ~reach image ~reference =
  best_shift image (pixel reference) ~reach

let clamp v n = max 0 (min (n - 1) v)

(* The smallest difference between the pixel and the aligned reference within
   [shift] pixels: what sway is left after the alignment changes no pixel, a
   shut eye changes its middle all the same. *)
let shifted_change (image : Gray_image.t) reference (ax, ay) x y =
  let v = float_of_int (Gray_image.get image x y) in
  let cx = clamp (x + ax) image.width and cy = clamp (y + ay) image.height in
  let best = ref Float.infinity in
  for
    sy = max 0 (cy - settings.shift)
    to min (image.height - 1) (cy + settings.shift)
  do
    for
      sx = max 0 (cx - settings.shift)
      to min (image.width - 1) (cx + settings.shift)
    do
      best :=
        Float.min !best (Float.abs (v -. reference.((sy * image.width) + sx)))
    done
  done;
  !best

(* Each pixel's smaller change from the two aligned references. *)
let change_from image (mb, ab) (ma, aa) =
  Array.init (String.length image.Gray_image.pixels) (fun p ->
      let x = p mod image.width and y = p / image.width in
      Float.min
        (shifted_change image mb ab x y)
        (shifted_change image ma aa x y))

let compute (frames : frame array) i =
  let before = references frames i ~before:true in
  let after = references frames i ~before:false in
  if Array.length before = 0 || Array.length after = 0 then None
  else
    let image = frames.(i).image in
    let size = String.length image.pixels in
    let aligned refs =
      let m = median_map refs ~size in
      (m, best_shift image (Array.get m) ~reach:settings.max_shift)
    in
    Some (change_from image (aligned before) (aligned after))

type t = {
  frames : frame Dynarray.t;
  kept : (int, Bytes.t) Hashtbl.t;  (** maps whose references are all in *)
  mutable settled : int;  (** frames before this one were settled *)
}

let expected_frames = 1024

let create () =
  {
    frames = Dynarray.create ();
    kept = Hashtbl.create expected_frames;
    settled = 0;
  }

let add t frame = Dynarray.add_last t.frames frame

let of_frames frames =
  let t = create () in
  Array.iter (add t) frames;
  t

let length t = Dynarray.length t.frames
let frame t i = Dynarray.get t.frames i

let to_bytes map =
  Bytes.init (Array.length map) (fun p ->
      Char.chr (min settings.max_change (int_of_float (Float.round map.(p)))))

let of_bytes b =
  Array.init (Bytes.length b) (fun p ->
      float_of_int (Char.code (Bytes.get b p)))

(* A map is final once a frame came [far_ms] after it. *)
let final t i =
  let n = length t in
  n > 0 && (frame t (n - 1)).t_ms -. (frame t i).t_ms >= settings.far_ms

let change_map t i =
  match Hashtbl.find_opt t.kept i with
  | Some b -> Some (of_bytes b)
  | None ->
      let map = compute (Dynarray.to_array t.frames) i in
      (match map with
      | Some m when final t i -> Hashtbl.replace t.kept i (to_bytes m)
      | _ -> ());
      Option.map (fun m -> of_bytes (to_bytes m)) map

let rec settle t =
  if t.settled < length t && final t t.settled then (
    ignore (change_map t t.settled : float array option);
    t.settled <- t.settled + 1;
    settle t)
