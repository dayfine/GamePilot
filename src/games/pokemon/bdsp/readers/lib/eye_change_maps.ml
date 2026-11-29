type frame = { t_ms : float; image : Gray_image.t }

type settings = {
  near_ms : float;  (** reference frames start this far from the frame *)
  far_ms : float;  (** and end this far *)
  shift : int;  (** pixels a frame may sway from its references *)
  max_change : int;  (** a change is kept as a byte *)
}

let settings = { near_ms = 200.; far_ms = 400.; shift = 1; max_change = 255 }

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

(* The smallest difference between the pixel and the reference within
   [shift] pixels: a sway of a pixel between the frame and its references
   changes no pixel, a shut eye changes its middle all the same. *)
let shifted_change (image : Gray_image.t) reference x y =
  let v = float_of_int (Gray_image.get image x y) in
  let best = ref Float.infinity in
  for
    sy = max 0 (y - settings.shift)
    to min (image.height - 1) (y + settings.shift)
  do
    for
      sx = max 0 (x - settings.shift)
      to min (image.width - 1) (x + settings.shift)
    do
      best :=
        Float.min !best (Float.abs (v -. reference.((sy * image.width) + sx)))
    done
  done;
  !best

let compute (frames : frame array) i =
  let before = references frames i ~before:true in
  let after = references frames i ~before:false in
  if Array.length before = 0 || Array.length after = 0 then None
  else
    let image = frames.(i).image in
    let size = String.length image.pixels in
    let mb = median_map before ~size and ma = median_map after ~size in
    Some
      (Array.init size (fun p ->
           let x = p mod image.width and y = p / image.width in
           Float.min (shifted_change image mb x y) (shifted_change image ma x y)))

type t = {
  frames : frame Dynarray.t;
  kept : (int, Bytes.t) Hashtbl.t;  (** maps whose references are all in *)
}

let expected_frames = 1024

let create () =
  { frames = Dynarray.create (); kept = Hashtbl.create expected_frames }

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
