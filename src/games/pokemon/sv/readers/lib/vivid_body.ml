open Standout_shapes

type range = { low : float; high : float }

let within r v = v >= r.low && v <= r.high

type rule = {
  filter : int;
  aspect : range;
  solid : range;
  least_width : float;
  tall : range;
  least_px : float;
  least_ring : float;  (** grass round its best piece *)
  possible : box -> bool;
}

let any_ring = 0.

(* Yellow is a Raichu's or a Girafarig's body; a hall's painted floor is
   taller. *)
let yellow =
  {
    filter = Standout_colours.yellow;
    aspect = { low = 0.25; high = 2. };
    solid = { low = 0.2; high = 1. };
    least_width = 16.;
    tall = { low = 24.; high = 360. };
    least_px = 300.;
    least_ring = any_ring;
    possible = Standout_place.possible_beside_player;
  }

(* A Volcarona's wing. A companion's neck and arm have its colour: the neck is
   wider (1.3 and more), the arm less solid (0.3). *)
let orange =
  {
    filter = Standout_colours.orange;
    aspect = { low = 0.45; high = 1.2 };
    solid = { low = 0.36; high = 1. };
    least_width = 24.;
    tall = { low = 24.; high = 300. };
    least_px = 0.;
    least_ring = any_ring;
    possible = Standout_place.possible;
  }

(* A Golduck on grass. Water and waterfalls are as blue, but wide or without
   grass round them. *)
let light_blue =
  {
    filter = Standout_colours.light_blue;
    aspect = { low = 0.3; high = 0.95 };
    solid = { low = 0.2; high = 0.55 };
    least_width = 16.;
    tall = { low = 60.; high = 600. };
    least_px = 0.;
    least_ring = 0.6;
    possible = Standout_place.possible;
  }

(* A Flamigo. A "!" and a light beam are narrow and solid, a pack is redder. *)
let hot_pink =
  {
    filter = Standout_colours.hot_pink;
    aspect = { low = 0.45; high = 2.3 };
    solid = { low = 0.25; high = 0.6 };
    least_width = 24.;
    tall = { low = 24.; high = 300. };
    least_px = 0.;
    least_ring = 0.6;
    possible = Standout_place.possible;
  }

(* A Flamigo in the shade is too dark for {!hot_pink}, which then finds pieces of
   it: the one that met the first walk in one run was never read. This pink is a
   person's red too, and grass all round tells them apart: on that walk 0.85 or
   more round the Flamigo, 0.77 or less round anything else of its shape. *)
let shaded_pink =
  {
    hot_pink with
    filter = Standout_colours.pink;
    aspect = { low = 0.35; high = 1. };
    least_ring = 0.81;
  }

(* The whole body before its bright part: the first one read is kept. *)
let rules = [ yellow; orange; light_blue; shaded_pink; hot_pink ]

let pieces filter blobs =
  List.filter
    (fun (b : Wire.Blob_find.blob) -> b.filter = filter && usable b)
    blobs

let sum = List.fold_left (fun n b -> n +. pixels b) 0.

(* Arven's vest is yellow, and his pack beside it olive: in the sun half as large
   as the vest, or more, in pieces up to the vest's width away. *)
let olive_share = 0.5

let on_a_pack ~olives ~px box =
  let w = width box in
  let around = { box with left = box.left -. w; right = box.right +. w } in
  let beside = List.filter (fun b -> touch around (box_around b [])) olives in
  sum beside >= olive_share *. px

let most_ring =
  List.fold_left
    (fun most (b : Wire.Blob_find.blob) ->
      Float.max most (Option.value ~default:0. b.ground))
    0.

let fits rule box ~px ~ring =
  let w = width box and h = height box in
  within rule.aspect (w /. h)
  && within rule.solid (px /. (w *. h))
  && within rule.tall h && w >= rule.least_width && px >= rule.least_px
  && ring >= rule.least_ring && rule.possible box

let body ~olives rule pieces =
  let px = sum pieces and ring = most_ring pieces in
  match pieces with
  | [] -> None
  | first :: rest ->
      let box = box_around first rest in
      if fits rule box ~px ~ring && not (on_a_pack ~olives ~px box) then
        Some box
      else None

let seen blobs =
  let olives = pieces Standout_colours.olive blobs in
  List.concat_map
    (fun rule ->
      pieces rule.filter blobs |> joined |> List.filter_map (body ~olives rule))
    rules
