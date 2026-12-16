type beam = { foot_x : float; foot_y : float; height : float; width : float }

let probe_id = "sv.far_item_beam"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* OpenCV's 8-bit HSV, written 0xffHHSSVV (hue 0..179). The core: a warm hue
   (0 to 25, or 150 to 179), saturation 8 to 50, value 240 or more; far beams
   measure saturation 13 to 50 there, median 20 to 40, where hands and gloves
   measure 50 to 120. The edge is Item_beam's pink: hue 169 to 6, saturation
   40 to 115, value 185 or more. Filters 0 and 1 are the core. *)
let core_low = Switch.Find_probe.filter { min = 0xff0008f0; max = 0xff1932ff }
let core_high = Switch.Find_probe.filter { min = 0xff9608f0; max = 0xffb332ff }
let edge_low = Switch.Find_probe.filter { min = 0xff0028b9; max = 0xff0673ff }
let edge_high = Switch.Find_probe.filter { min = 0xffa928b9; max = 0xffb373ff }
let core_filters = 2

(* The meadow's grass, lit or shaded: hue 35 to 95, saturation 60 or more,
   value 40 or more; its share of an 8-pixel ring around each blob. *)
let grass = Switch.Find_probe.filter { min = 0xff233c28; max = 0xff5fffff }
let ring_px = 8.
let min_area = 4.

(* A piece is 4 pixels tall or more: the daemon drops the rest. *)
let min_piece_height = 4.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ grass ], ring_px)
       ~filters:[ core_low; core_high; edge_low; edge_high ]
       ~min_size:(1., min_piece_height) ~min_area ())

(* A piece is no wider than 6 plus 0.3 of its height. Two pieces join when
   their columns come within 4 pixels and their rows leave a gap of 10 or
   less. *)
type piece_rule = { width : float; slant : float; columns : float; gap : float }

let piece_rule = { width = 6.; slant = 0.3; columns = 4.; gap = 10. }

let is_piece (b : Wire.Blob_find.blob) =
  b.h >= min_piece_height && b.w <= piece_rule.width +. (piece_rule.slant *. b.h)

let joins (a : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  let columns = Float.min (a.x +. a.w) (b.x +. b.w) -. Float.max a.x b.x in
  let gap = Float.max a.y b.y -. Float.min (a.y +. a.h) (b.y +. b.h) in
  columns >= -.piece_rule.columns && gap <= piece_rule.gap

let add groups piece =
  let joined, apart =
    List.partition (fun g -> List.exists (joins piece) g) groups
  in
  (piece :: List.concat joined) :: apart

type group = {
  left : float;
  top : float;
  right : float;
  bottom : float;
  pixels : float;
  core : float;
  edge : float;  (** the pixels of every filter but the low-hue core *)
  grass : float;  (** its pieces' grass shares, weighted by their heights *)
}

let pixels_of (p : Wire.Blob_find.blob) = p.fill *. p.w *. p.h

let summary (first : Wire.Blob_find.blob) rest =
  let pieces = first :: rest in
  let start =
    {
      left = first.x;
      top = first.y;
      right = first.x;
      bottom = first.y;
      pixels = 0.;
      core = 0.;
      edge = 0.;
      grass = 0.;
    }
  in
  let step g (p : Wire.Blob_find.blob) =
    let px = pixels_of p in
    {
      left = Float.min g.left p.x;
      top = Float.min g.top p.y;
      right = Float.max g.right (p.x +. p.w);
      bottom = Float.max g.bottom (p.y +. p.h);
      pixels = g.pixels +. px;
      core = (g.core +. if p.filter < core_filters then px else 0.);
      edge = (g.edge +. if p.filter >= 1 then px else 0.);
      grass = g.grass +. (Option.value ~default:0. p.ground *. p.h);
    }
  in
  let g = List.fold_left step start pieces in
  let heights =
    List.fold_left (fun s (p : Wire.Blob_find.blob) -> s +. p.h) 0. pieces
  in
  { g with grass = g.grass /. heights }

(* Where no beam is read: the frame's sides (12 pixels), its top 200 rows (no
   item lies on the sky), the minimap (x 1580 on, below 740). *)
type view = {
  side : float;
  frame_width : float;
  min_foot : float;
  minimap_left : float;
  minimap_top : float;
}

let view =
  {
    side = 12.;
    frame_width = 1920.;
    min_foot = 200.;
    minimap_left = 1580.;
    minimap_top = 740.;
  }

let in_view ~x ~foot =
  x >= view.side
  && x <= view.frame_width -. view.side
  && foot >= view.min_foot
  && not (x >= view.minimap_left && foot >= view.minimap_top)

(* A beam is 24 to 400 pixels tall with 1.5 to 10 of its pixels a row, no
   more than 0.85 of them edge (the alert mark is all edge), and as wide as a
   base plus 0.12 of its height. *)
type pillar = {
  min_height : float;
  max_height : float;
  min_mean : float;
  max_mean : float;
  max_edge_share : float;
  width_slant : float;
}

let pillar =
  {
    min_height = 24.;
    max_height = 400.;
    min_mean = 1.5;
    max_mean = 10.;
    max_edge_share = 0.85;
    width_slant = 0.12;
  }

(* A bright one: 150 core pixels or more, 0.2 grass around, a base width of 8.
   Beams beside the waypoint's rock have little grass around them. Any other
   (dim): a base width of 6, 0.3 grass around, and 0.4 grass or 0.3 of its
   pixels edge. *)
type bright = { core : float; grass : float; base_width : float }

let bright_rule = { core = 150.; grass = 0.2; base_width = 8. }

type dim = {
  base_width : float;
  min_grass : float;
  plain_grass : float;
  edge_share : float;
}

let dim_rule =
  { base_width = 6.; min_grass = 0.3; plain_grass = 0.4; edge_share = 0.3 }

(* In front of the player (x 860 to 1060, below row 600), where the gloves
   are: 0.4 of its pixels core and 0.35 grass around. *)
type player = {
  left : float;
  right : float;
  top : float;
  core_share : float;
  grass : float;
}

let player =
  { left = 860.; right = 1060.; top = 600.; core_share = 0.4; grass = 0.35 }

let in_front_of_player ~x ~foot =
  x >= player.left && x <= player.right && foot >= player.top

let bright (g : group) ~height ~width =
  g.core >= bright_rule.core
  && g.grass >= bright_rule.grass
  && width <= bright_rule.base_width +. (pillar.width_slant *. height)

let dim (g : group) ~x ~height ~width =
  width <= dim_rule.base_width +. (pillar.width_slant *. height)
  && g.grass >= dim_rule.min_grass
  && (g.grass >= dim_rule.plain_grass
     || g.edge >= dim_rule.edge_share *. g.pixels)
  && pillar.min_mean <= g.pixels /. height
  && not
       (in_front_of_player ~x ~foot:g.bottom
       && (g.core < player.core_share *. g.pixels || g.grass < player.grass))

let is_beam (g : group) ~x ~height ~width =
  let mean = g.pixels /. height in
  in_view ~x ~foot:g.bottom
  && height >= pillar.min_height
  && height <= pillar.max_height
  && mean <= pillar.max_mean
  && g.edge <= pillar.max_edge_share *. g.pixels
  && (bright g ~height ~width || dim g ~x ~height ~width)

let beam_of = function
  | [] -> None
  | first :: rest ->
      let g = summary first rest in
      let height = g.bottom -. g.top and width = g.right -. g.left in
      let x = (g.left +. g.right) *. 0.5 in
      if is_beam g ~x ~height ~width then
        Some { foot_x = x; foot_y = g.bottom; height; width }
      else None

let beams m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_piece |> List.fold_left add [] |> List.filter_map beam_of
  |> List.sort (fun a b -> compare b.height a.height)
