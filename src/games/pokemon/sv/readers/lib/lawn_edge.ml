(* A box of 32 pixels holds enough blades of grass to be smooth; half a box a
   step finds the end to 16 pixels. *)
let box_px = 32
let step_px = 16

(* How far a box's colour may lie from the lawn's, in logarithms of colour
   ratios, and how much of its brightness its colours may vary by. Chosen on
   seven pictures marked by hand, checked on eight others. *)
let tint_off = 0.4
let rough = 0.3

type edge = { degrees_right : float; row : float }

(* The columns looked up, in degrees right of the camera: nearly the whole
   picture, which shows 37 to each side. *)
let leftmost = -34
let columns_apart = 4
let column_count = 18
let columns = List.init column_count (fun i -> leftmost + (columns_apart * i))
let probe_id column i = Printf.sprintf "sv.lawn_edge.%d.%d" column i

let radians degrees =
  let half_turn = 180. in
  Float.of_int degrees *. Float.pi /. half_turn

let middle_x column =
  (Sv_rules.Camera_focal.full_hd_width_px /. 2.)
  +. (Sv_rules.Camera_focal.full_hd_px *. Float.tan (radians column))

(* The lowest row that shows ground there: below it are his own body, the round
   map or who says what. *)
let lowest_row column =
  let his_width = 7 and above_him = 486. in
  let map_left = 1536. and above_map = 745. in
  let above_speaker = 800. in
  if abs column < his_width then above_him
  else if middle_x column > map_left then above_map
  else above_speaker

(* Rows beside his feet that no words cover: between a speaker's name and what
   is said, and under it. Their lawn's colour is what the rest is held against. *)
let under_the_name = 876
let under_the_words = 1040
let beside_him = [ under_the_name; under_the_words ]

let is_beside_him column =
  let nearest = 10 and furthest = 22 in
  abs column >= nearest && abs column <= furthest

let tops column =
  let last = int_of_float (lowest_row column) - box_px in
  List.init ((last / step_px) + 1) (fun i -> i * step_px)
  @ if is_beside_him column then beside_him else []

let probes ~picture =
  let box column i y =
    let x = int_of_float (middle_x column) - (box_px / 2) in
    let x = max 0 (min (Switch.Native_box.frame_width - box_px) x) in
    Switch.Box_color.probe ~picture ~id:(probe_id column i)
      { x; y; w = box_px; h = box_px }
  in
  List.concat_map
    (fun column -> List.concat (List.mapi (box column) (tops column)))
    columns

type seen = { top : int; blue : float; red : float; varies : float }

(* Added to every channel, so that the ratios of nearly black grass stay calm. *)
let dark = 4.

(* Added to a box's brightness, so that nearly black grass is not called rough. *)
let dark_box = 36.

let look (s : Switch.Box_color.stats) top =
  let over part = Float.log ((s.mean.g +. dark) /. (part +. dark)) in
  let sum = Switch.Solid_color.sum in
  {
    top;
    blue = over s.mean.b;
    red = over s.mean.r;
    varies = sum s.stddev /. (sum s.mean +. dark_box);
  }

let column_of m column =
  let boxes =
    List.mapi
      (fun i top ->
        Option.map
          (fun s -> look s top)
          (Switch.Box_color.read m (probe_id column i)))
      (tops column)
  in
  if List.for_all Option.is_some boxes then Some (List.filter_map Fun.id boxes)
  else None

let median values =
  let a = Array.of_list (List.sort Float.compare values) in
  a.(Array.length a / 2)

(* From shaded to sunlit lawn: its direction and length in (green over blue,
   green over red), and the shaded end along it. *)
let to_sun_blue = 0.184
let to_sun_red = -0.983
let sun_from_shade = 1.14
let along (b, r) = (b *. to_sun_blue) +. (r *. to_sun_red)
let across (b, r) = (r *. to_sun_blue) -. (b *. to_sun_red)

let shade_along =
  let blue = 0.25 and red = 1.59 in
  along (blue, red)

(* Lawn anywhere between sun and shade, from the lawn beside him. *)
let is_lawn (blue, red) =
  let shaded = along (blue, red) -. shade_along < sun_from_shade /. 2. in
  let least = if shaded then 0. else -.sun_from_shade in
  fun s ->
    let off = (s.blue -. blue, s.red -. red) in
    s.varies <= rough
    && Float.abs (across off) <= tint_off
    && along off >= least -. tint_off
    && along off <= least +. sun_from_shade +. tint_off

let edge_of ends_at lawn column seen =
  let bottom s = Float.of_int (s.top + box_px) in
  let lowest = lowest_row column in
  (* [foot]: where the lawn stopped, None while on lawn *)
  let rec up foot = function
    | [] -> Option.value foot ~default:0.
    | s :: above when lawn s -> (
        match foot with
        | Some foot when ends_at ~foot ~again:(bottom s) -> foot
        | _ -> up None above)
    | s :: above -> up (Some (Option.value foot ~default:(bottom s))) above
  in
  match List.rev (List.filter (fun s -> bottom s <= lowest) seen) with
  | [] -> None
  | nearest :: _ as all ->
      let row = up None all in
      if row >= bottom nearest then None
      else Some { degrees_right = Float.of_int column; row }

(* Rock or a rider beside him darkens some of those boxes: only the greenest of
   them are surely lawn. *)
let surely_lawn = 0.3

let greenest beside =
  let green s = across (s.blue, s.red) in
  let sorted =
    List.sort (fun a b -> Float.compare (green b) (green a)) beside
  in
  let n = Float.of_int (List.length sorted) in
  List.filteri (fun i _ -> Float.of_int i < surely_lawn *. n) sorted

let beside seen =
  let of_column (column, boxes) =
    if is_beside_him column then
      List.filter (fun s -> List.mem s.top beside_him) boxes
    else []
  in
  List.concat_map of_column seen

let read ~ends_at m =
  let of_column column =
    Option.map (fun s -> (column, s)) (column_of m column)
  in
  let seen = List.filter_map of_column columns in
  if List.compare_lengths seen columns < 0 then None
  else
    let sure = greenest (beside seen) in
    let middle of_box = median (List.map of_box sure) in
    let lawn = is_lawn (middle (fun s -> s.blue), middle (fun s -> s.red)) in
    Some (List.filter_map (fun (c, s) -> edge_of ends_at lawn c s) seen)
