module EBF = Eye_blink_frames
module ECM = Eye_change_maps

type settings = {
  candidates_per_size : int;
  min_spacing : int;  (** pixels between two candidates of one size *)
  align_reach : int;  (** pixels a frame is lined up with the source over *)
}

let settings = { candidates_per_size = 3; min_spacing = 4; align_reach = 8 }

let blink_frames (found : EBF.found) =
  List.concat_map
    (fun (r : EBF.run) -> List.init (r.last - r.first + 1) (( + ) r.first))
    found.runs

(* Adds [map] to [total], each pixel moved by [(dx, dy)]. *)
let add_shifted (source : Gray_image.t) total map (dx, dy) =
  let w = source.width and h = source.height in
  Array.iteri
    (fun p v ->
      let x = (p mod w) + dx and y = (p / w) + dy in
      if x >= 0 && x < w && y >= 0 && y < h then
        total.((y * w) + x) <- total.((y * w) + x) +. v)
    map

(* Adds a frame's change map to [total], moved onto the source frame's
   picture: the player stood elsewhere at each blink. *)
let add_aligned capture ~(source : Gray_image.t) total i =
  match ECM.change_map capture i with
  | None -> false
  | Some map ->
      ECM.alignment ~reach:settings.align_reach (ECM.frame capture i).image
        ~reference:source
      |> add_shifted source total map;
      true

(* The mean change of the frames, on the source frame's picture. *)
let mean_change capture ~source indices =
  let source = (ECM.frame capture source).image in
  let total = Array.make (String.length source.pixels) 0. in
  let added =
    List.length (List.filter (add_aligned capture ~source total) indices)
  in
  if added = 0 then None
  else Some (Array.map (fun v -> v /. float_of_int added) total)

(* Mean blink change less mean open change, per pixel. *)
let contrast frames found ~source ~noise =
  let heat = mean_change frames ~source (blink_frames found) in
  match (heat, mean_change frames ~source noise) with
  | Some h, Some n -> Some (Array.mapi (fun p v -> v -. n.(p)) h)
  | Some h, None -> Some h
  | None, _ -> None

let far_enough (x, y) (cx, cy) =
  max (abs (x - cx)) (abs (y - cy)) >= settings.min_spacing

(* The [candidates_per_size] best windows of one size, each at least
   [min_spacing] from the better ones. *)
let keep_apart kept (_, x, y) =
  if
    List.length kept < settings.candidates_per_size
    && List.for_all (far_enough (x, y)) kept
  then (x, y) :: kept
  else kept

(* [n] positions from [reach] in, so that a window keeps the whole of
   its search inside the frames: one at the capture's edge (the player's other
   eye, cut off) can't be scored fairly as he sways. *)
let inner ~reach n = List.init (max 0 (n - (2 * reach))) (( + ) reach)

(* The window's weighted centre of the (positive) contrast it holds. *)
let centroid ~width contrast (x, y, w, h) =
  let total = ref 0. and sx = ref 0. and sy = ref 0. in
  for j = y to y + h - 1 do
    for i = x to x + w - 1 do
      let v = Float.max 0. contrast.((j * width) + i) in
      total := !total +. v;
      sx := !sx +. (v *. float_of_int i);
      sy := !sy +. (v *. float_of_int j)
    done
  done;
  if !total <= 0. then None else Some (!sx /. !total, !sy /. !total)

(* The window of size [n] centred on [c], kept [reach] in from the
   edges of [size]. *)
let around ~reach c n size =
  let start = int_of_float (Float.round (c -. (float_of_int (n - 1) /. 2.))) in
  max reach (min (size - n - reach) start)

(* A blink is narrower than the windows that hold it, and they hold the same
   change: the one centred on it. *)
let centred ~reach ~width ~height contrast (x, y, w, h) =
  match centroid ~width contrast (x, y, w, h) with
  | None -> (x, y)
  | Some (cx, cy) -> (around ~reach cx w width, around ~reach cy h height)

let windows ~reach ~width ~height contrast (w, h) =
  let sums = Box_sums.make ~width ~height contrast in
  let row y = List.map (fun x -> (Box_sums.sum sums ~x ~y ~w ~h, x, y)) in
  let mean (x, y) = Box_sums.sum sums ~x ~y ~w ~h /. float_of_int (w * h) in
  let xs = inner ~reach (width - w + 1) in
  List.concat_map (fun y -> row y xs) (inner ~reach (height - h + 1))
  |> List.sort (fun (a, _, _) (b, _, _) -> Float.compare b a)
  |> List.fold_left keep_apart []
  |> List.rev_map (fun (x, y) ->
         let x, y = centred ~reach ~width ~height contrast (x, y, w, h) in
         (mean (x, y), (x, y, w, h)))

let candidates frames found ~source ~noise ~reach sizes =
  let image = (ECM.frame frames 0).image in
  match contrast frames found ~source ~noise with
  | None -> []
  | Some c ->
      List.concat_map
        (windows ~reach ~width:image.Gray_image.width ~height:image.height c)
        sizes
      |> List.stable_sort (fun (a, _) (b, _) -> Float.compare b a)
      |> List.map snd
