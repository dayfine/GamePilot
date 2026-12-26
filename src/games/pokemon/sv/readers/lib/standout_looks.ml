open Standout_shapes

let any = { low = 0.; high = infinity }
let aspect s = width s.box /. height s.box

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
let orange_body = 0.55

let low_warm_look =
  {
    warm_look with
    warm_share = { any with low = orange_body };
    paint_of_warm = { any with high = 0.35 };
  }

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
