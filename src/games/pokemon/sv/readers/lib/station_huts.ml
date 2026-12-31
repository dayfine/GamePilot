type panel = Wire.Upright_quads.quad
type row = { box : Switch.Native_box.t; panels : Wire.Upright_quads.quad list }

type limits = {
  round_edge : float;
      (** px: how far above and below the grass's edge panels are looked for *)
  paleness_step : int;  (** panels are looked for at each multiple of it *)
  least_height : float;  (** px, of a panel *)
  least_width : float;
      (** of its height: a narrower strip of cliff is as pale and as straight *)
  most_width : float;
      (** of its height: a wall seen from the front is about as wide as it is
          tall, and from the side narrower; cliff between two posts is wider *)
  least_fit : float;  (** of a pale patch to its four-sided outline *)
  shrunk : float;  (** the picture is searched this many times smaller *)
  foot_off_edge : float;
      (** of the panel's height: its foot above or below where grass begins *)
  corners_apart : float;
      (** of the height: how much higher one of two facing corners may be *)
  least_likeness : float;
      (** the smaller panel's width, height to the larger's *)
  overlap : float;  (** px: two panels of one row may cover each other *)
  most_grass_over : float;
      (** a share: with more grass right above it, a row is no hut *)
}

let limits =
  {
    round_edge = 270.;
    paleness_step = 14;
    least_height = 39.;
    least_width = 0.25;
    most_width = 1.15;
    least_fit = 0.75;
    shrunk = 1.5;
    foot_off_edge = 0.3;
    corners_apart = 0.12;
    least_likeness = 0.5;
    overlap = 4.;
    most_grass_over = 0.5;
  }

let probe_id = "sv.station_huts.panels"

let probe ~picture line =
  let params =
    Wire.Upright_quads.params ~line ~above:limits.round_edge
      ~below:limits.round_edge ~first_level:limits.paleness_step
      ~level_step:limits.paleness_step ~min_height:limits.least_height
      ~min_fit:limits.least_fit ~scale:(1. /. limits.shrunk)
      ~over:[ Grass_edge.grass_colours ]
      ~hsv:true ()
  in
  let whole : Switch.Native_box.t =
    {
      x = 0;
      y = 0;
      w = Switch.Native_box.frame_width;
      h = Switch.Native_box.frame_height;
    }
  in
  match (Switch.Native_box.probe_box ~picture whole, params) with
  | Some box, Ok params ->
      [ Wire.upright_quads_probe ~id:probe_id ~box ~delivery:Every params ]
  | _ -> []

let mean (a, b) = (a +. b) /. 2.
let width (p : panel) = p.right -. p.left
let height (p : panel) = mean p.bottom -. mean p.top

(* The middle one of the grass's rows under the panel. *)
let edge_under line (p : panel) =
  let first = int_of_float p.left in
  let columns = int_of_float p.right - first + 1 in
  let row i = Grass_edge.row_at line (float_of_int (first + i)) in
  let rows = Array.of_list (List.filter_map row (List.init columns Fun.id)) in
  Array.sort Float.compare rows;
  let n = Array.length rows in
  if n = 0 then None else Some (mean (rows.((n - 1) / 2), rows.(n / 2)))

let wall_sized p =
  let of_height = width p /. height p in
  height p >= limits.least_height
  && limits.least_width <= of_height
  && of_height <= limits.most_width

(* On the edge of the lawn he stands on, or on grass that a near rock parts from
   it in the picture. *)
let stands_on_grass line m (p : panel) =
  let foot = mean p.bottom and within = limits.foot_off_edge *. height p in
  let near edge = Float.abs (foot -. edge) <= within in
  Option.fold ~none:false ~some:near (edge_under line p)
  || Grass_edge.begins_at m ~within ~from:p.left ~upto:p.right foot

let hut_wall line m p = wall_sized p && stands_on_grass line m p

(* [b] is in [a]'s row, to its right: about the same size, with the corners that
   face each other equally high. Between them there is room for one wall that was
   not read. *)
let joined (a : panel) (b : panel) =
  let low = Float.min (height a) (height b) in
  let narrow, wide =
    (Float.min (width a) (width b), Float.max (width a) (width b))
  in
  let meet = limits.corners_apart *. low in
  let gap = b.left -. a.right in
  gap >= -.limits.overlap
  && gap <= wide +. (2. *. meet)
  && narrow >= limits.least_likeness *. wide
  && low >= limits.least_likeness *. Float.max (height a) (height b)
  && Float.abs (snd a.top -. fst b.top) <= meet
  && Float.abs (snd a.bottom -. fst b.bottom) <= meet

type chain = { count : int; from : float; last : panel; before : panel list }

let alone (p : panel) = { count = 1; from = p.left; last = p; before = [] }

let continued chain p =
  {
    chain with
    count = chain.count + 1;
    last = p;
    before = chain.last :: chain.before;
  }

(* More panels, then further to the left. *)
let longer a b = a.count > b.count || (a.count = b.count && a.from < b.from)

(* The best row that ends at [p]; [earlier] holds those ending to its left. *)
let best_to earlier p =
  let extend best chain =
    let next = continued chain p in
    if joined chain.last p && longer next best then next else best
  in
  List.fold_left extend (alone p) earlier

let chains panels =
  let by_left (a : panel) (b : panel) = Float.compare a.left b.left in
  let add found p = found @ [ best_to found p ] in
  List.fold_left add [] (List.stable_sort by_left panels)

let longest_row panels =
  let better a b =
    a.count > b.count
    || (a.count = b.count && a.last.right -. a.from > b.last.right -. b.from)
  in
  List.fold_left
    (fun best chain ->
      match best with
      | Some kept when not (better chain kept) -> best
      | _ -> Some chain)
    None (chains panels)

let grass_over panels =
  let share (p : panel) = Option.value ~default:0. p.over in
  List.fold_left (fun sum p -> sum +. share p) 0. panels
  /. float_of_int (List.length panels)

let box_around panels : Switch.Native_box.t =
  let least f = List.fold_left (fun m p -> Float.min m (f p)) Float.infinity in
  let left = least (fun (p : panel) -> p.left) panels in
  let top =
    least (fun (p : panel) -> Float.min (fst p.top) (snd p.top)) panels
  in
  let right = -.least (fun (p : panel) -> -.p.right) panels in
  let bottom =
    -.least
        (fun (p : panel) -> -.Float.max (fst p.bottom) (snd p.bottom))
        panels
  in
  let x = int_of_float left and y = int_of_float top in
  { x; y; w = int_of_float right - x; h = int_of_float bottom - y }

let read line m =
  match Effects.probe m probe_id with
  | Some (Wire.Upright_quads quads) -> (
      match longest_row (List.filter (hut_wall line m) quads) with
      | Some { count; last; before; _ } when count > 1 ->
          let panels = List.rev (last :: before) in
          if grass_over panels >= limits.most_grass_over then None
          else Some { box = box_around panels; panels }
      | _ -> None)
  | _ -> None

let degrees_right row =
  Sv_rules.Camera_focal.degrees_right
    (float_of_int row.box.x +. (float_of_int row.box.w /. 2.))
