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
  yellows : Wire.Blob_find.blob list;
  reds : Wire.Blob_find.blob list;
}

let any_ring = 0.

(* The least grass round a wing as low as people's heads: 0.32 of a Volcarona's,
   and under 0.1 of most of a person's skin. *)
let least_ring_of_skin = 0.25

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

(* A Volcarona's wing. A person's skin has its colour: a companion's neck is
   wider (1.3 and more), an arm less solid (0.3), and a face or a hand has hair or
   a sleeve round it, not grass ({!is_skin}). *)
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

(* A Golduck on a river's bed or a path, with no grass round it: as wide as tall
   when it comes with its arms out. Most of a water's edge is narrower, and most
   of a hall's painted wall less solid. *)
let light_blue_on_bare_ground =
  {
    light_blue with
    aspect = { low = 0.5; high = 1.15 };
    solid = { low = 0.22; high = 0.55 };
    least_ring = any_ring;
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
let rules =
  [
    yellow; orange; light_blue; light_blue_on_bare_ground; shaded_pink; hot_pink;
  ]

let of_colour colour = List.filter (Standout_colours.is colour)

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

(* A companion's vest under a pack's strap is as low and as short as a Pokémon
   half hidden by the player or a hill's edge, but not so yellow: more of it is
   as green as paint. *)
let most_paint = Standout_looks.low_warm_look.paint_of_warm

let unpainted around box =
  let sum_in blobs = pixels_of_all (List.filter (inside box) blobs) in
  within most_paint (sum_in around.paints /. Float.max 1. (sum_in around.warms))

let possible rule around box =
  rule.possible box
  || rule.colour = Standout_colours.Yellow
     && Standout_place.possible_beside_hair_and_pack box
     && unpainted around box

(* An orange Pokémon has yellow on it, or the paler yellow of paint: a
   Girafarig's legs, a Buizel's collar. Skin has neither. *)
let is_skin rule around box ~ring =
  rule.colour = Standout_colours.Orange
  && Player_parts.as_low_as_a_head box
  && ring < least_ring_of_skin
  && not
       (List.exists
          (fun b -> touch box (box_around b []))
          (around.yellows @ around.paints))

(* Penny's hair is as blue as a Golduck in the shade, and its ends are red: of
   the blue, 0.23 and more on every picture seen. A wild one that low in the
   picture touches less, unless it stands against a red pack. *)
let least_red_of_hair = 0.2

let is_hair rule around box ~px =
  rule.colour = Standout_colours.Light_blue
  && Player_parts.as_low_as_a_head box
  &&
  let ends = List.filter (fun b -> touch box (box_around b [])) around.reds in
  pixels_of_all ends >= least_red_of_hair *. px

let fits rule around box ~px ~ring =
  let w = width box and h = height box in
  within rule.aspect (w /. h)
  && within rule.solid (px /. (w *. h))
  && within rule.tall h && w >= rule.least_width && px >= rule.least_px
  && ring >= rule.least_ring
  && (not (is_skin rule around box ~ring))
  && (not (is_hair rule around box ~px))
  && possible rule around box

let body around rule pieces =
  let px = pixels_of_all pieces and ring = most_ring pieces in
  match pieces with
  | [] -> None
  | first :: rest ->
      let box = box_around first rest in
      if
        fits rule around box ~px ~ring
        && not (on_a_pack ~olives:around.olives ~px box)
      then Some box
      else None

(* Yellow and orange pieces that touch the text are left out: with them, more is
   read that is no Pokémon. *)
let seen all =
  let blobs = List.filter (usable (Not_text (text all))) all in
  let around =
    {
      olives = of_colour Standout_colours.Olive blobs;
      warms = of_colour Standout_colours.Warm all;
      paints = of_colour Standout_colours.Wall_paint all;
      yellows = of_colour Standout_colours.Yellow all;
      reds = List.filter Standout_colours.(among [ Red; Pink; Hot_pink ]) all;
    }
  in
  List.concat_map
    (fun rule ->
      of_colour rule.colour blobs
      |> joined
      |> List.filter_map (body around rule))
    rules
