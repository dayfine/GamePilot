open Standout_shapes

type kind = Warm | Dark_blue | Red_and_white | Violet | Vivid
type sighting = { kind : kind; at : Overworld_pokemon.sighting }

let probe_id = "sv.standout_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* OpenCV 8-bit HSV, 0xffHHSSVV (hue in half degrees). Shaded grass is hue
   75-90, sunlit about 61, and blue soil in the shade up to 100, so everything
   from 34 to 100 is ground. The other hues are cut where a wild Pokémon and a
   person part: a shaded Girafarig is hue 22, V 75; a Corviknight 112-115 with S
   over 145, a companion's shirt 110-115 with S under 130. *)
let filter = Switch.Find_probe.filter
let warm = filter { min = 0xff0e5a28; max = 0xff21ffff }

(* The greener part of {!warm}: all of a research station's yellow walls and
   door frames, the edges of a Girafarig's and a Raichu's yellow. *)
let wall_paint = filter { min = 0xff1c5a28; max = 0xff21ffff }
let red = filter { min = 0xff003c32; max = 0xff0dffff }
let pink = filter { min = 0xffa03c32; max = 0xffb3ffff }
let vivid_blue = filter { min = 0xff6d9132; max = 0xff82ffff }
let soft_blue = filter { min = 0xff65373c; max = 0xff9f90ff }
let pale = filter { min = 0xff00005a; max = 0xffb336ff }

(* Grass, blue flowers, water and rock stop at hue 112; a Venomoth, an Espeon
   and a Chansey go past it. *)
let violet = filter { min = 0xff711e3c; max = 0xff9f90ff }

(* Only what is violet and light: a shape of its own, whatever stands behind it
   ({!Violet_body}). Shaded path and rock stop at hue 111, a shaded Venomoth's
   median is 114 to 118: of the thresholds this hue alone has no room, one less
   reads rock. *)
let light_violet = filter { min = 0xff711c8c; max = 0xff8c50ff }
let ground = filter { min = 0xff223719; max = 0xff64ffff }
let min_area = 60.
let ring_px = 12.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ ground ], ring_px)
       ~filters:
         ([ warm; red; pink; vivid_blue; soft_blue; pale; violet; light_violet ]
         @ Standout_colours.vivid @ [ wall_paint ])
       ~min_area ())

let any = { low = 0.; high = infinity }
let aspect s = width s.box /. height s.box

type stance = {
  min_best_ring : float;
  min_ringed : float;
  aspects : range;
  heights : range;
  min_width : float;
  min_solid : float;
}

(* Something that stands on the grass, not a strip of rock, soil or light. *)
let stance =
  {
    min_best_ring = 0.5;
    min_ringed = 0.6;
    aspects = { low = 0.25; high = 2.6 };
    heights = { low = 24.; high = 600. };
    min_width = 14.;
    min_solid = 0.2;
  }

let stands_out s =
  Standout_place.possible_but_low s.box
  && s.best_ring >= stance.min_best_ring
  && s.ringed >= stance.min_ringed
  && within stance.aspects (aspect s)
  && within stance.heights (height s.box)
  && width s.box >= stance.min_width
  && s.solid > stance.min_solid

(* What a kind's shape is made of; the colours as shares of its pixels. *)
type look = {
  warm_share : range;
  red_share : range;
  pink_share : range;
  reds : range;  (** red and pink together *)
  pink_of_red : range;  (** pink over red *)
  vivid : range;
  soft : range;
  pales : range;
  blues : range;  (** vivid and soft blue together *)
  pastel : range;  (** soft blue and pale together *)
  violets : range;
  paint_of_warm : range;
  aspect_of_box : range;
  tall : range;
  filled : range;
}

let any_look =
  {
    warm_share = any;
    red_share = any;
    pink_share = any;
    reds = any;
    pink_of_red = any;
    vivid = any;
    soft = any;
    pales = any;
    blues = any;
    pastel = any;
    violets = any;
    paint_of_warm = any;
    aspect_of_box = any;
    tall = any;
    filled = any;
  }

let least_warm = 0.2
let most_paint = 0.69

(* A companion's face or orange tie is too small a share of them. A station's
   yellow wall is mostly of its paint's hue (0.71 or more), a Pokémon less so
   (0.67 at most); {!part_of_a_wall} takes the pieces of wall with less. *)
let warm_look =
  {
    any_look with
    warm_share = { any with low = least_warm };
    paint_of_warm = { any with high = most_paint };
  }

(* The player's red pack comes with vivid blue trousers; a Braviary has none. A
   companion's shirt, trousers and hair are red with hardly any pink; a
   Braviary's red has half as much or more. A Braviary with less is not read,
   rather than reading people. *)
let red_and_white_look =
  {
    any_look with
    reds = { any with low = 0.12 };
    pink_share = { any with low = 0.12 };
    pink_of_red = { any with low = 0.45 };
    vivid = { any with high = 0.03 };
    soft = { any with low = 0.02 };
    pales = { any with low = 0.12 };
    aspect_of_box = { any with low = 0.5 };
    tall = { any with low = 40. };
  }

(* Companions wear blue trousers and berets too, but are upright, and mostly
   soft blue shirts and grey packs. *)
let dark_blue_look =
  {
    any_look with
    vivid = { any with low = 0.17 };
    blues = { any with low = 0.93 };
    red_share = { any with high = 0.005 };
    pink_share = { any with high = 0.01 };
    pales = { any with high = 0.06 };
    aspect_of_box = { any with low = 0.65 };
    tall = { any with low = 55. };
  }

(* A companion's shirt has a little violet in it, but comes with vivid blue; the
   player's own Lycanroc is white with no soft blue. *)
let violet_look =
  {
    any_look with
    violets = { any with low = 0.3 };
    soft = { any with low = 0.08 };
    pastel = { any with low = 0.85 };
    warm_share = { any with high = 0.02 };
    vivid = { any with high = 0.03 };
    aspect_of_box = { any with low = 0.5 };
    tall = { any with high = 320. };
    filled = { any with low = 0.27 };
  }

(* A shoe is as violet as a small Pokémon, but has no pale part. *)
let small_violet_look = { violet_look with pales = { any with low = 0.04 } }
let large_violet_look = { violet_look with tall = { low = 45.; high = 320. } }

(* On falling ground a Pokémon far off stands as low as a companion's shoes. A
   yellow body is told from a person by how much of it is yellow (0.63 or more,
   a person's hair 0.48 at most), and from a sparkle by how little of that is
   greenish (0.17 at most, a sparkle's 0.5). *)
let low_warm_look =
  {
    warm_look with
    warm_share = { any with low = 0.55 };
    paint_of_warm = { any with high = 0.35 };
  }

let low_looks = [ (Warm, low_warm_look) ]

let looks =
  [
    (Warm, warm_look);
    (Red_and_white, red_and_white_look);
    (Dark_blue, dark_blue_look);
    (Violet, small_violet_look);
    (Violet, large_violet_look);
  ]

let some_red = 0.001
let paint_of_warm s = s.colours.wall_paint /. Float.max some_red s.colours.warm

let fits s look =
  let c = s.colours in
  List.for_all
    (fun (range, v) -> within range v)
    [
      (look.warm_share, c.warm);
      (look.red_share, c.red);
      (look.pink_share, c.pink);
      (look.reds, c.red +. c.pink);
      (look.pink_of_red, c.pink /. Float.max some_red c.red);
      (look.vivid, c.vivid_blue);
      (look.soft, c.soft_blue);
      (look.pales, c.pale);
      (look.blues, c.vivid_blue +. c.soft_blue);
      (look.pastel, c.soft_blue +. c.pale);
      (look.violets, c.violet);
      (look.paint_of_warm, paint_of_warm s);
      (look.aspect_of_box, aspect s);
      (look.tall, height s.box);
      (look.filled, s.solid);
    ]

(* A piece of a yellow door frame between its ivy can have as little of the
   paint's hue as a Pokémon's tail. The yellow beside it tells them apart: by a
   piece of wall it is more wall (0.87 of it paint or more), by a tail it is the
   body (0.36 at most). *)
let least_paint_of_wall = 0.3
let least_paint_beside = 2000.
let least_paint_of_beside = 0.6

let part_of_a_wall s =
  paint_of_warm s >= least_paint_of_wall
  && s.paint_beside >= least_paint_beside
  && s.paint_beside >= least_paint_of_beside *. s.warm_beside

let kind_of s =
  let looks =
    if Standout_place.part_of_a_person s.box then low_looks else looks
  in
  if stands_out s && not (part_of_a_wall s) then
    List.find_opt (fun (_, look) -> fits s look) looks |> Option.map fst
  else None

let where s : Overworld_pokemon.sighting =
  let b = s.box in
  { x = b.left; y = b.top; w = width b; h = height b; grass = s.best_ring }

let sighting_of s = Option.map (fun kind -> { kind; at = where s }) (kind_of s)
let nearer a b = compare (b.at.y +. b.at.h) (a.at.y +. a.at.h)

(* A body read by its colour alone whose whole shape was read too, or that was
   read by another of its colours, is that Pokémon once. *)
let with_bodies kind bodies sightings =
  let add found box =
    if List.exists (fun s -> touch box (Violet_body.box_at s.at)) found then
      found
    else { kind; at = Violet_body.sighting box } :: found
  in
  List.fold_left add sightings bodies

let blobs m = Switch.Find_probe.read m probe_id

let seen m =
  let found = blobs m in
  shapes found
  |> List.filter_map sighting_of
  |> with_bodies Violet (Violet_body.seen found)
  |> with_bodies Vivid (Vivid_body.seen found)
  |> List.sort nearer

let sightings m = List.map (fun s -> s.at) (seen m)

(* What may be a near Pokémon, though letters, the picture's edge or a companion
   hide half of it: its feet this low, its sides this long, and this share of
   what is round it grass. *)
type near = { feet : float; side : float; ring : float }

let near = { feet = 650.; side = 24.; ring = 0.3 }

let may_be_near s =
  s.box.bottom >= near.feet
  && Standout_place.possible_but_low s.box
  && height s.box >= near.side
  && width s.box >= near.side
  && s.best_ring >= near.ring

let doubtful m =
  shapes ~near:true (blobs m) |> List.filter may_be_near |> List.map where
