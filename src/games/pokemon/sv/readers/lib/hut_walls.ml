type row = {
  left : float;
  right : float;
  top : float;
  feet : float;
  walls : int;
}

let probe_id name = "sv.station_huts." ^ name

let blobs_in ~picture name box params =
  Switch.Find_probe.probe ~picture ~id:(probe_id name) box params

let blobs m name = Switch.Find_probe.read m (probe_id name)
let bottom (b : Wire.Blob_find.blob) = b.y +. b.h
let filter = Switch.Find_probe.filter

(* Colours are 0xffHHSSVV: hue, saturation, value. *)
type light = {
  name : string;
  wall : Wire.Blob_find.filter;
  stripe : Wire.Blob_find.filter;
  stripe_index : int;  (** of [stripe] in the stripes' probe *)
  least_grass_v : int;  (** of the grass at their feet *)
  between_walls : float;
      (** at most, of a wall's height. In shade a lamp lights the wall with the
          door, which is then missing from the row. *)
}

let sun =
  {
    name = "sun";
    wall = filter { min = 0xff0000b5; max = 0xffb429ff };
    stripe = filter { min = 0xff622da5; max = 0xff78aaff };
    stripe_index = 0;
    least_grass_v = 131;
    between_walls = 0.7;
  }

let shade =
  {
    name = "shade";
    wall = filter { min = 0xff642d76; max = 0xff7068c8 };
    stripe = filter { min = 0xff686c86; max = 0xff72acd7 };
    stripe_index = 1;
    least_grass_v = 70;
    between_walls = 1.1;
  }

(* A wall is an upright patch of the walls' colour with grass at its feet.
   Neighbours touch at their stripes and eaves, so what is narrower or lower
   than a part is dropped first. *)
type wall_rule = {
  part_width : float;
  part_height : float;
  least_area : float;
  least_wide : float;
  least_high : float;
  least_width : float;  (** of its height *)
  filled : float;  (** of its box *)
  filled_beside : float;
      (** of a wall that ends at the player's head, whose round side and a pale
          path are in its box *)
  grass_within : float;
  grass_within_heights : float;
  grass_under : float;  (** of its columns *)
  below_the_top : float;
      (** one that begins higher is cut by the picture's top, and may be a rock
      *)
}

let wall_rule =
  {
    part_width = 4.4;
    part_height = 14.7;
    least_area = 50.;
    least_wide = 6.;
    least_high = 21.;
    least_width = 0.3;
    filled = 0.62;
    filled_beside = 0.4;
    grass_within = 18.;
    grass_within_heights = 0.5;
    grass_under = 0.6;
    below_the_top = 6.;
  }

(* Where the stripe under the roofs lies, of the row's height from its top. *)
let stripe_above = 0.3
let stripe_below = 0.4

(* The player's head, when the camera is behind the player. *)
let head_left = 900
let head_right = 1017
let looked_at = 810

type part = Everywhere | Left_of_head | Right_of_head

let box_of : part -> Switch.Native_box.t = function
  | Everywhere ->
      { x = 0; y = 0; w = Switch.Native_box.frame_width; h = looked_at }
  | Left_of_head -> { x = 0; y = 0; w = head_left; h = looked_at }
  | Right_of_head ->
      {
        x = head_right;
        y = 0;
        w = Switch.Native_box.frame_width - head_right;
        h = looked_at;
      }

let walls_name light part =
  "walls." ^ light.name
  ^
  match part with
  | Everywhere -> ""
  | Left_of_head -> ".left"
  | Right_of_head -> ".right"

let wall_probes ~picture light =
  let r = wall_rule in
  let params =
    Wire.Blob_find.params ~hsv:true ~filters:[ light.wall ]
      ~min_area:r.least_area
      ~min_size:(r.least_wide, r.least_high)
      ~open_size:(r.part_width, r.part_height)
      ~ground:
        ([ Grass_edge.grass ~least_value:light.least_grass_v ], r.grass_within)
      ~ground_under:r.grass_within_heights ()
  in
  List.concat_map
    (fun part -> blobs_in ~picture (walls_name light part) (box_of part) params)
    [ Everywhere; Left_of_head; Right_of_head ]

let least_stripe_area = 9.

let probes ~picture =
  List.concat_map (wall_probes ~picture) [ sun; shade ]
  @ blobs_in ~picture "stripes" (box_of Everywhere)
      (Wire.Blob_find.params ~hsv:true
         ~filters:[ sun.stripe; shade.stripe ]
         ~min_area:least_stripe_area ())

let high row = row.feet -. row.top
let wide row = row.right -. row.left
let whole row = row.top > wall_rule.below_the_top

let is_wall ~filled (b : Wire.Blob_find.blob) =
  b.w >= wall_rule.least_width *. b.h
  && b.fill >= filled
  && Option.value ~default:0. b.ground >= wall_rule.grass_under

let walls m light part =
  let filled =
    match part with
    | Everywhere -> wall_rule.filled
    | Left_of_head | Right_of_head -> wall_rule.filled_beside
  in
  blobs m (walls_name light part)
  |> List.filter (is_wall ~filled)
  |> List.map (fun (b : Wire.Blob_find.blob) ->
         {
           left = b.x;
           right = b.x +. b.w;
           top = b.y;
           feet = bottom b;
           walls = 1;
         })
  |> List.sort (fun a b ->
         compare (a.left, a.right, a.top) (b.left, b.right, b.top))

(* The length of the line these stretches cover. *)
let covered stretches =
  let add (total, reached) (from, until) =
    ( total +. Float.max 0. (until -. Float.max from reached),
      Float.max reached until )
  in
  fst (List.fold_left add (0., neg_infinity) (List.sort compare stretches))

(* The share of the row's columns with the stripe near their top. A blob higher
   than the row is a shaded cliff behind it, of the stripe's blue. *)
let striped m light row =
  let top = row.top -. (stripe_above *. high row)
  and low = row.top +. (stripe_below *. high row) in
  let over (b : Wire.Blob_find.blob) =
    if
      b.filter = light.stripe_index
      && b.h <= high row
      && b.y < low
      && bottom b > top
    then
      let from = Float.max row.left b.x
      and until = Float.min row.right (b.x +. b.w) in
      if until > from then Some (from, until) else None
    else None
  in
  covered (List.filter_map over (blobs m "stripes")) /. wide row

let between_walls light = light.between_walls
