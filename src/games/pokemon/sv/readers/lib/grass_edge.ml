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
    from_row = 990;
    begins_within = 126.;
    gap = 42.;
    least_area = 27.;
    least_columns = 12;
    far_share = 0.3;
    at_the_top = 9.;
  }

(* 0xffHHSSVV: hue, saturation, value. *)
let grass_colours =
  Switch.Find_probe.filter { min = 0xff2a3200; max = 0xff5fffff }

let grass ~least_value =
  let hue, saturation, _ = grass_colours.low in
  { grass_colours with low = (hue, saturation, least_value) }

let darkest_grass = 40
let any_grass = grass ~least_value:darkest_grass

let strips =
  let group from count =
    List.init count (fun i -> from + (i * rule.strip_step))
  in
  group rule.left_of_player rule.strips_left
  @ group rule.right_of_player rule.strips_right

let strip_name = string_of_int

let probes ~picture =
  let params =
    Wire.Blob_find.params ~hsv:true ~filters:[ any_grass ]
      ~min_area:rule.least_area ()
  in
  List.concat_map
    (fun x ->
      blobs_in ~picture (strip_name x)
        { x; y = 0; w = rule.strip_width; h = rule.from_row }
        params)
    strips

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

let read m =
  let edges = List.filter_map (edge_of_strip m) strips in
  if List.length edges < rule.least_columns then None
  else
    let edge = quantile rule.far_share edges in
    Some (if edge <= rule.at_the_top then 0. else edge)

(* Of the picture, in pixels of the 1920x1080 frame. *)
let focal_length = 1260.

let degrees_off px =
  let half_turn = 180. in
  Float.atan (px /. focal_length) *. half_turn /. Float.pi

let middle_row = float_of_int Switch.Native_box.frame_height /. 2.
let degrees_below edge = degrees_off (edge -. middle_row)
