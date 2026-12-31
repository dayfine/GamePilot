type sight = Rock | Riverbed | No_grass | Other

type strip = {
  sight : sight;
  top : float option;  (** of the grass *)
  far : float;  (** rows of grass with other ground before them *)
}

type t = strip array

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

type bank = {
  ground_before : float;  (** rows of other ground, above the waist *)
  head_top : float;
      (** what begins lower is as near as the player's head: a green backpack *)
  least_rows : float;  (** less is a tuft, or leaves over a rock *)
  least_strips : int;
}

(* Grass across other ground, such as the far bank of a river. *)
let bank =
  { ground_before = 40.; head_top = 440.; least_rows = 16.; least_strips = 3 }

let far_grass grass =
  let is_far (b : Wire.Blob_find.blob) =
    b.y < bank.head_top
    && b.y +. b.h <= float_of_int height -. bank.ground_before
  in
  List.filter is_far grass
  |> List.fold_left
       (fun sum (b : Wire.Blob_find.blob) -> sum +. (b.h *. b.fill))
       0.

let strip_of blobs =
  let grass = List.filter is_grass blobs in
  let far = far_grass grass in
  match largest grass with
  | None -> { sight = No_grass; top = None; far }
  | Some grass when grass.y <= at_the_top ->
      { sight = Other; top = Some grass.y; far }
  | Some grass ->
      let fills is = share_above grass.y (List.filter is blobs) > least_share in
      let sight =
        if fills is_rock then Rock else if fills is_bed then Riverbed else Other
      in
      { sight; top = Some grass.y; far }

let read m =
  let strip i =
    match Effects.probe m (probe_id i) with
    | Some (Wire.Find { blobs }) -> Some (strip_of blobs)
    | _ -> None
  in
  let seen = List.filter_map strip (List.init strips Fun.id) in
  if List.length seen = strips then Some (Array.of_list seen) else None

(* Of a place counted in strips. *)
let degrees_right strip =
  Sv_rules.Camera_focal.degrees_right (strip *. float_of_int strip_width)

(* Near rock hides the grass wholly. *)
let may_be_rock strip =
  match strip.sight with Rock | No_grass -> true | Riverbed | Other -> false

(* The rock is followed leftward from the picture's right edge, over a gap a
   sunlit face makes. Before a Pokémon in front of it the grass is read to end
   much lower: past it the grass ends at the same height again. *)
let edge_strips = 5
let least_at_edge = 3
let widest_gap = 2
let hidden_below = 60.
let same_height = 30.

(* How much lower the grass ends in one strip than in another. *)
let lower strip ~than =
  match (strip.top, than.top) with
  | Some top, Some other -> Some (top -. other)
  | _ -> None

let rock_on_the_right t =
  let goes_on last i =
    let by = lower t.(i) ~than:t.(last) in
    let level =
      Option.fold by ~none:false ~some:(fun by -> Float.abs by <= same_height)
    in
    may_be_rock t.(i)
    && (last - i <= widest_gap + 1 || (t.(i).sight = Rock && level))
  in
  let rec follow last ~gap i =
    if i < 0 || gap > widest_gap then last
    else if goes_on last i then follow i ~gap:0 (i - 1)
    else
      let hidden =
        Option.fold
          (lower t.(i) ~than:t.(last))
          ~none:false
          ~some:(fun by -> by > hidden_below)
      in
      follow last ~gap:(if hidden then gap else gap + 1) (i - 1)
  in
  let at_edge =
    List.filter
      (fun i -> may_be_rock t.(i))
      (List.init edge_strips (fun i -> strips - 1 - i))
  in
  match at_edge with
  | first :: _ when List.length at_edge >= least_at_edge ->
      Some (degrees_right (float_of_int (follow first ~gap:0 first)))
  | _ -> None

let least_bed = 4

let riverbed t =
  let at =
    List.filter (fun i -> t.(i).sight = Riverbed) (List.init strips Fun.id)
  in
  let count = List.length at in
  if count < least_bed then None
  else
    let middle = float_of_int (List.nth at (count / 2)) +. 0.5 in
    Some (degrees_right middle)

(* Runs of strips next to each other, as (first, last). *)
let runs is =
  List.fold_left
    (fun runs i ->
      match runs with
      | _ when not (is i) -> runs
      | (first, last) :: rest when last = i - 1 -> (first, i) :: rest
      | _ -> (i, i) :: runs)
    [] (List.init strips Fun.id)

let grass_beyond t =
  let width (first, last) = last - first + 1 in
  let wider best run =
    match best with Some b when width b >= width run -> best | _ -> Some run
  in
  match
    List.fold_left wider None (runs (fun i -> t.(i).far >= bank.least_rows))
  with
  | Some ((first, last) as run) when width run >= bank.least_strips ->
      Some (degrees_right (float_of_int (first + last + 1) /. 2.))
  | Some _ | None -> None
