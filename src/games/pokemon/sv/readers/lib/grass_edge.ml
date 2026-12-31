let probe_id name = "sv.grass_edge." ^ name

let blobs_in ~picture name box params =
  Switch.Find_probe.probe ~picture ~id:(probe_id name) box params

let blobs m name = Switch.Find_probe.read m (probe_id name)
let bottom (b : Wire.Blob_find.blob) = b.y +. b.h

type rule = {
  strip_width : int;
  strip_step : int;
  left_of_player : int;  (** the first strip there *)
  strips_left : int;
  right_of_player : int;  (** the first there, up to the minimap *)
  strips_right : int;
  behind_player : int;  (** the first strip there *)
  strips_behind : int;
  from_row : int;  (** grass is followed upward from here *)
  begins_within : float;  (** above [from_row], or the column shows none *)
  gap : float;  (** of another colour within the grass: blue shade, flowers *)
  least_area : float;
  least_columns : int;
  far_share : float;
      (** of the columns reach further up than the edge told: near rocks hide it
          in some *)
  at_the_top : float;  (** an edge this near the picture's top is the top *)
}

let rule =
  {
    strip_width = 3;
    strip_step = 24;
    left_of_player = 180;
    strips_left = 26;
    right_of_player = 1140;
    strips_right = 18;
    behind_player = 804;
    strips_behind = 14;
    from_row = 990;
    begins_within = 126.;
    gap = 42.;
    least_area = 27.;
    least_columns = 12;
    far_share = 0.3;
    at_the_top = 9.;
  }

(* 0xffHHSSVV: hue, saturation, value. Shade is as dark as the least value. *)
let grass_colours =
  Switch.Find_probe.filter { min = 0xff2a3228; max = 0xff5fffff }

let strips_from first count =
  List.init count (fun i -> first + (i * rule.strip_step))

let strips =
  strips_from rule.left_of_player rule.strips_left
  @ strips_from rule.right_of_player rule.strips_right

(* The player hides the foot of these, so they do not say where grass begins. *)
let strips_behind_player = strips_from rule.behind_player rule.strips_behind
let strip_name = string_of_int

let grass_in ~picture ~down_to x =
  blobs_in ~picture (strip_name x)
    { x; y = 0; w = rule.strip_width; h = down_to }
    (Wire.Blob_find.params ~hsv:true ~filters:[ grass_colours ]
       ~min_area:rule.least_area ())

let probes ~picture =
  List.concat_map (grass_in ~picture ~down_to:rule.from_row) strips

let line_probes ~picture =
  let down_to = Switch.Native_box.frame_height in
  probes ~picture
  @ List.concat_map (grass_in ~picture ~down_to) strips_behind_player

(* The top of the grass that begins at the column's foot. *)
let edge_of_strip m x =
  let lowest_first =
    List.sort
      (fun a b -> Float.compare (bottom b) (bottom a))
      (blobs m (strip_name x))
  in
  let rec follow top = function
    | (b : Wire.Blob_find.blob) :: above when top -. bottom b <= rule.gap ->
        follow (Float.min top b.y) above
    | _ -> top
  in
  match lowest_first with
  | b :: above when bottom b >= float_of_int rule.from_row -. rule.begins_within
    ->
      Some (follow b.y above)
  | _ -> None

(* Between the two nearest values, as numpy's quantile. *)
let quantile share values =
  let sorted = Array.of_list (List.sort Float.compare values) in
  let last = Array.length sorted - 1 in
  let at = share *. float_of_int last in
  let i = int_of_float at in
  let next = sorted.(min last (i + 1)) in
  sorted.(i) +. ((at -. float_of_int i) *. (next -. sorted.(i)))

let edges m =
  let seen =
    List.filter_map
      (fun x -> Option.map (fun edge -> (x, edge)) (edge_of_strip m x))
      strips
  in
  if List.length seen < rule.least_columns then None else Some seen

type line = (float * float) list

let rec row_at line x =
  match line with
  | (x0, y0) :: ((x1, y1) :: _ as rest) ->
      if x <= x0 then Some y0
      else if x < x1 then Some (y0 +. ((y1 -. y0) *. (x -. x0) /. (x1 -. x0)))
      else row_at rest x
  | [ (_, y) ] -> Some y
  | [] -> None

(* The top of the highest grass that reaches below [row], where the columns
   beside the player put the edge; [row] without any. *)
let edge_behind_player m row x =
  let tops =
    List.filter_map
      (fun (b : Wire.Blob_find.blob) ->
        if bottom b > row then Some b.y else None)
      (blobs m (strip_name x))
  in
  match tops with
  | [] -> row
  | top :: others -> List.fold_left Float.min top others

let begins_at m ~within ~from ~upto row =
  let is_near (b : Wire.Blob_find.blob) = Float.abs (b.y -. row) <= within in
  let is_under x = from <= float_of_int x && float_of_int x <= upto in
  let under = List.filter is_under strips in
  let begins x = List.exists is_near (blobs m (strip_name x)) in
  under <> [] && List.for_all begins under

let line_through m edges =
  let middle x = float_of_int (x + (rule.strip_width / 2)) in
  let beside = List.map (fun (x, edge) -> (middle x, edge)) edges in
  let behind x =
    Option.map
      (fun row -> (middle x, edge_behind_player m row x))
      (row_at beside (middle x))
  in
  List.merge
    (fun (a, _) (b, _) -> Float.compare a b)
    beside
    (List.filter_map behind strips_behind_player)

let line m = Option.map (line_through m) (edges m)

let read m =
  Option.map
    (fun edges ->
      let edge = quantile rule.far_share (List.map snd edges) in
      if edge <= rule.at_the_top then 0. else edge)
    (edges m)

let middle_row = float_of_int Switch.Native_box.frame_height /. 2.

let degrees_below edge =
  let half_turn = 180. in
  Float.atan ((edge -. middle_row) /. Sv_rules.Camera_focal.full_hd_px)
  *. half_turn /. Float.pi
