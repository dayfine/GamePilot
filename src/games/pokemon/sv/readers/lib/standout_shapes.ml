type box = { left : float; right : float; top : float; bottom : float }

let box_of (b : Wire.Blob_find.blob) =
  { left = b.x; right = b.x +. b.w; top = b.y; bottom = b.y +. b.h }

let join a b =
  {
    left = Float.min a.left b.left;
    right = Float.max a.right b.right;
    top = Float.min a.top b.top;
    bottom = Float.max a.bottom b.bottom;
  }

let width b = b.right -. b.left
let height b = b.bottom -. b.top

(* A cliff or the sky joins everything before it into one box. *)
let backdrop_side = 700.

(* The minimap's corner, and the rows of subtitles and prompts. *)
let minimap = { left = 1560.; right = 1590.; top = 720.; bottom = 755. }
let subtitle_top = 780.

(* Joined letters read up to 49.5 px tall; with something pale behind them they
   can pass this. *)
let letter_height = 50.

let usable ?(near = false) (b : Wire.Blob_find.blob) =
  let x = box_of b in
  let in_minimap =
    x.left > minimap.left && x.right > minimap.right
    && x.bottom > minimap.bottom
  in
  b.w < backdrop_side && b.h < backdrop_side
  && (b.y < subtitle_top || (near && b.h > letter_height))
  && not in_minimap

(* The pieces of one Pokémon (body, mane, legs) lie this close together. *)
let piece_gap = 9.

let closer_than gap a b =
  a.left -. gap < b.right
  && b.left -. gap < a.right
  && a.top -. gap < b.bottom
  && b.top -. gap < a.bottom

let touch = closer_than piece_gap

let joined blobs =
  let add groups b =
    let near, apart =
      List.partition
        (List.exists (fun other -> touch (box_of b) (box_of other)))
        groups
    in
    (b :: List.concat near) :: apart
  in
  List.fold_left add [] blobs

(* The share of a shape's pixels in each colour. *)
type colours = {
  warm : float;
  red : float;
  pink : float;
  vivid_blue : float;
  soft_blue : float;
  pale : float;
  violet : float;
  wall_paint : float;
}

type shape = {
  box : box;
  colours : colours;
  solid : float;  (** its pixels over its box's *)
  best_ring : float;  (** the most ground round any piece *)
  ringed : float;  (** the ground round every piece, over the box's outline *)
  warm_beside : float;  (** warm pixels near the box and not in it *)
  paint_beside : float;  (** those of the walls' paint among them *)
}

let sum f = List.fold_left (fun total b -> total +. f b) 0.
let pixels (b : Wire.Blob_find.blob) = b.fill *. b.w *. b.h
let pixels_of_all = sum pixels

type range = { low : float; high : float }

let within r v = v >= r.low && v <= r.high
let ring (b : Wire.Blob_find.blob) = Option.value ~default:0. b.ground

(* The colour whose pixels the others' already hold. *)
let is_violet = Standout_colours.(is Violet)
let is_warm = Standout_colours.(is Warm)
let is_wall_paint = Standout_colours.(is Wall_paint)

(* Pieces a shape is measured against, its own among them. *)
type held = {
  warms : Wire.Blob_find.blob list;
  violets : Wire.Blob_find.blob list;
  paints : Wire.Blob_find.blob list;
}

let inside box b =
  let x = box_of b and half v w = v +. (w /. 2.) in
  let cx = half x.left (width x) and cy = half x.top (height x) in
  cx >= box.left && cx <= box.right && cy >= box.top && cy <= box.bottom

(* A wall's next pieces past its ivy lie this near. *)
let beside_px = 200.

let beside box blobs =
  let is_beside b =
    closer_than beside_px box (box_of b) && not (inside box b)
  in
  sum pixels (List.filter is_beside blobs)

let colours_of held blobs =
  let all = sum pixels blobs in
  let share colour =
    sum pixels (List.filter (Standout_colours.is colour) blobs)
    /. Float.max 1. all
  in
  {
    warm = share Warm;
    red = share Red;
    pink = share Pink;
    vivid_blue = share Vivid_blue;
    soft_blue = share Soft_blue;
    pale = share Pale;
    violet = sum pixels held.violets /. Float.max 1. all;
    wall_paint = sum pixels held.paints /. Float.max 1. all;
  }

let box_around first rest =
  List.fold_left (fun a b -> join a (box_of b)) (box_of first) rest

let shape_of held first rest =
  let blobs = first :: rest in
  let box = box_around first rest in
  let outline (b : Wire.Blob_find.blob) = b.w +. b.h in
  {
    box;
    colours =
      colours_of
        {
          held with
          violets = List.filter (inside box) held.violets;
          paints = List.filter (inside box) held.paints;
        }
        blobs;
    solid = sum pixels blobs /. (width box *. height box);
    best_ring = List.fold_left (fun g b -> Float.max g (ring b)) 0. blobs;
    ringed =
      sum (fun b -> outline b *. ring b) blobs /. (width box +. height box);
    warm_beside = beside box held.warms;
    paint_beside = beside box held.paints;
  }

(* Its joined pieces are shapes of their own. *)
let light_violets blobs =
  List.filter Standout_colours.(is Light_violet) blobs
  |> List.filter (fun b -> usable b)
  |> joined

(* What the pieces of a whole body are found by, the violet ones among them. *)
let of_whole_body =
  Standout_colours.(
    among [ Warm; Red; Pink; Vivid_blue; Soft_blue; Pale; Violet ])

let shapes ?near blobs =
  let violets, others =
    List.filter of_whole_body blobs |> List.partition is_violet
  in
  let held =
    {
      warms = List.filter is_warm blobs;
      violets;
      paints = List.filter is_wall_paint blobs;
    }
  in
  let shape = function
    | [] -> None
    | first :: rest -> Some (shape_of held first rest)
  in
  List.filter (usable ?near) others |> joined |> List.filter_map shape
