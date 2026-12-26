open Standout_shapes

type rule = {
  colour : Standout_colours.t;
  aspect : range;
  solid : range;
  least_width : float;
  tall : range;
  least_px : float;
  least_ring : float;  (** grass round its best piece *)
  possible : box -> bool;
}

(* What else the picture holds, to tell a body from. *)
type around = {
  olives : Wire.Blob_find.blob list;
  warms : Wire.Blob_find.blob list;
  paints : Wire.Blob_find.blob list;
  pack_top : float option;
}

let any_ring = 0.

(* Yellow is a Raichu's or a Girafarig's body; a hall's painted floor is
   taller. *)
let yellow =
  {
    colour = Standout_colours.Yellow;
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
    colour = Standout_colours.Orange;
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
    colour = Standout_colours.Light_blue;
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
    colour = Standout_colours.Hot_pink;
    aspect = { low = 0.45; high = 2.3 };
    solid = { low = 0.25; high = 0.6 };
    least_width = 24.;
    tall = { low = 24.; high = 300. };
    least_px = 0.;
    least_ring = 0.6;
    possible = Standout_place.possible;
  }

(* A Flamigo in the shade is too dark for {!hot_pink}, which finds only pieces of
   it. This pink is a person's red too, but the grass goes further round a
   Flamigo: 0.85 or more, 0.77 at most round anything else. *)
let shaded_pink =
  {
    hot_pink with
    colour = Standout_colours.Pink;
    aspect = { low = 0.35; high = 1. };
    least_ring = 0.81;
  }

(* The whole body before its bright part: the first one read is kept. *)
let rules = [ yellow; orange; light_blue; shaded_pink; hot_pink ]
let pieces colour = List.filter (Standout_colours.is colour)

(* Arven's vest is yellow, and his pack beside it olive: in the sun half as large
   as the vest, or more, in pieces up to the vest's width away. *)
let olive_share = 0.5

let on_a_pack ~olives ~px box =
  let w = width box in
  let around = { box with left = box.left -. w; right = box.right +. w } in
  let beside = List.filter (fun b -> touch around (box_around b [])) olives in
  pixels_of_all beside >= olive_share *. px

let most_ring =
  List.fold_left
    (fun most (b : Wire.Blob_find.blob) ->
      Float.max most (Option.value ~default:0. b.ground))
    0.

(* A companion's shoe or pack is as low and as short as a Pokémon half hidden by
   the player or a hill's edge, but not so yellow: of a low Pokémon's yellow 0.17
   at most is as green as paint. *)
let most_paint = Standout_looks.low_warm_look.paint_of_warm
let sum_in box blobs = pixels_of_all (List.filter (inside box) blobs)
let warm_in around box = Float.max 1. (sum_in box around.warms)

let unpainted around box =
  let paint = sum_in box around.paints in
  within most_paint (paint /. warm_in around box)

(* The player's brown hair shines yellow on up to 0.35 of it, seen from the
   front in a station's hall; a Pokémon's warm colours are 0.5 yellow or more. *)
let least_yellow_of_warm = 0.5

let behind_player around box ~px =
  let behind pack_top = Standout_place.behind_players_body ~pack_top box in
  Option.fold ~none:false ~some:behind around.pack_top
  && px >= least_yellow_of_warm *. warm_in around box

let yellow_though_hidden around box ~px =
  (Standout_place.beside_players_middle box || behind_player around box ~px)
  && Standout_place.feet_shown box
  && unpainted around box

let possible rule around box ~px =
  rule.possible box
  || rule.colour = Standout_colours.Yellow
     && yellow_though_hidden around box ~px

(* What the arm hides of a body is not a part of it that is hollow. *)
let shown =
  let area b = width b *. height b in
  List.fold_left (fun a part -> a +. area part) 0.

let fits rule around box ~parts ~px ~ring =
  let w = width box and h = height box in
  within rule.aspect (w /. h)
  && within rule.solid (px /. shown parts)
  && within rule.tall h && w >= rule.least_width && px >= rule.least_px
  && ring >= rule.least_ring
  && possible rule around box ~px

let box_of_part = function
  | [] -> None
  | first :: rest -> Some (box_around first rest)

let body around rule parts =
  let pieces = List.concat parts in
  let px = pixels_of_all pieces and ring = most_ring pieces in
  match pieces with
  | [] -> None
  | first :: rest ->
      let box = box_around first rest in
      let parts = List.filter_map box_of_part parts in
      if
        fits rule around box ~parts ~px ~ring
        && not (on_a_pack ~olives:around.olives ~px box)
      then Some box
      else None

(* The player's arm swings before a Pokémon behind it and cuts it in two. *)
let arm_px = 24.

let past_arm a b =
  let one_body p q =
    let p = box_around p [] and q = box_around q [] in
    Standout_place.beside_player p
    && Standout_place.beside_player q
    && closer_than arm_px p q
  in
  List.exists (fun p -> List.exists (one_body p) b) a

(* Each body as the parts of it that show. *)
let joined_past_arm parts =
  let add bodies part =
    let same, others = List.partition (List.exists (past_arm part)) bodies in
    (part :: List.concat same) :: others
  in
  List.fold_left add [] parts

let bodies_of rule blobs =
  let parts = pieces rule.colour blobs |> joined in
  if rule.colour = Standout_colours.Yellow then joined_past_arm parts
  else List.map (fun part -> [ part ]) parts

let seen all =
  let blobs = List.filter (usable ~text:(text all)) all in
  let around =
    {
      olives = pieces Standout_colours.Olive blobs;
      warms = pieces Standout_colours.Warm all;
      paints = pieces Standout_colours.Wall_paint all;
      pack_top =
        Pack_pieces.find all
        |> Option.map (fun (p : Pack_pieces.across_and_top) -> p.top_row);
    }
  in
  List.concat_map
    (fun rule -> bodies_of rule blobs |> List.filter_map (body around rule))
    rules
