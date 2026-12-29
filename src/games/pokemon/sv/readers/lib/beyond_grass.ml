type sight = Rock | Riverbed | No_grass | Other
type t = sight array

let probe_id i = "sv.beyond_grass." ^ string_of_int i
let strips = 40
let strip_width = Switch.Native_box.frame_width / strips

(* Down to the player's waist: the edge ahead is above it. *)
let height = 760
let least_area = 60.

(* 0xffHHSSVV: hue, saturation, value. The rock is dark, blue or grey. The
   river is light and faintly blue, its bed as its water, where a sunlit boulder
   is plain grey. *)
let rock_blue = Switch.Find_probe.filter { min = 0xff600000; max = 0xffb4ff72 }
let rock_grey = Switch.Find_probe.filter { min = 0xff000000; max = 0xff5f4572 }
let pale_blue = Switch.Find_probe.filter { min = 0xff5a165f; max = 0xffb45fff }

(* A blob's [filter] counts along these. *)
let filters = [ Grass_edge.grass_colours; rock_blue; rock_grey; pale_blue ]
let is_grass (b : Wire.Blob_find.blob) = b.filter = 0
let is_rock (b : Wire.Blob_find.blob) = b.filter = 1 || b.filter = 2
let is_bed (b : Wire.Blob_find.blob) = b.filter = 3

let probes ~picture =
  let params =
    Wire.Blob_find.params ~hsv:true ~filters ~min_area:least_area ()
  in
  let box i : Switch.Native_box.t =
    { x = i * strip_width; y = 0; w = strip_width; h = height }
  in
  List.concat
    (List.init strips (fun i ->
         Switch.Find_probe.probe ~picture ~id:(probe_id i) (box i) params))

(* How many of a blob's pixels lie between two rows. *)
let pixels ~from ~until (b : Wire.Blob_find.blob) =
  let rows = Float.min (b.y +. b.h) until -. Float.max b.y from in
  b.w *. b.fill *. Float.max 0. rows

let largest blobs =
  let size (b : Wire.Blob_find.blob) = b.w *. b.h *. b.fill in
  List.fold_left
    (fun best b ->
      match best with Some a when size a >= size b -> best | _ -> Some b)
    None blobs

(* What fills this much of the rows right above the grass stands there. *)
let rows_above = 24.
let least_share = 0.4
let at_the_top = 6.

let share_above row blobs =
  let from = Float.max 0. (row -. rows_above) in
  List.fold_left (fun sum b -> sum +. pixels ~from ~until:row b) 0. blobs
  /. (float_of_int strip_width *. (row -. from))

let sight_of blobs =
  match largest (List.filter is_grass blobs) with
  | None -> No_grass
  | Some grass when grass.y <= at_the_top -> Other
  | Some grass ->
      let fills is = share_above grass.y (List.filter is blobs) > least_share in
      if fills is_rock then Rock else if fills is_bed then Riverbed else Other

let read m =
  let strip i =
    match Effects.probe m (probe_id i) with
    | Some (Wire.Find { blobs }) -> Some (sight_of blobs)
    | _ -> None
  in
  let seen = List.filter_map strip (List.init strips Fun.id) in
  if List.length seen = strips then Some (Array.of_list seen) else None

(* Of a place counted in strips. *)
let degrees_right strip =
  Sv_rules.Camera_focal.degrees_right (strip *. float_of_int strip_width)

(* Near rock hides the grass wholly. *)
let may_be_rock = function Rock | No_grass -> true | Riverbed | Other -> false

(* The rock is followed leftward from the picture's right edge, over a gap a
   Pokémon or a sunlit face makes. *)
let edge_strips = 5
let least_at_edge = 3
let widest_gap = 2

let rock_on_the_right t =
  let rec follow last i =
    if i < 0 || last - i > widest_gap + 1 then last
    else follow (if may_be_rock t.(i) then i else last) (i - 1)
  in
  let at_edge =
    List.filter
      (fun i -> may_be_rock t.(i))
      (List.init edge_strips (fun i -> strips - 1 - i))
  in
  match at_edge with
  | first :: _ when List.length at_edge >= least_at_edge ->
      Some (degrees_right (float_of_int (follow first first)))
  | _ -> None

let least_bed = 4

let riverbed t =
  let at = List.filter (fun i -> t.(i) = Riverbed) (List.init strips Fun.id) in
  let count = List.length at in
  if count < least_bed then None
  else
    let middle = float_of_int (List.nth at (count / 2)) +. 0.5 in
    Some (degrees_right middle)
