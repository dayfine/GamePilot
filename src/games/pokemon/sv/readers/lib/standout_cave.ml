open Standout_shapes

let filter = Switch.Find_probe.filter

(* The floor's stone is hue 101 to 106 lit or shaded, S 130 and more, and paler
   far off. *)
let stone = filter { min = 0xff5e462d; max = 0xff70ffff }

(* OpenCV 8-bit HSV, 0xffHHSSVV. A Garganacl's blocks are as pale as a crystal's
   faces: the crystal's vivid light tells them apart. *)
let warm = filter { min = 0xff053c32; max = 0xff21ffff }
let yellow = filter { min = 0xff1b3c32; max = 0xff21ffff }
let pink_low = filter { min = 0xff00165a; max = 0xff04ffff }
let pink_high = filter { min = 0xffa0165a; max = 0xffb3ffff }
let pale = filter { min = 0xff00005f; max = 0xffb346ff }
let crystal_light = filter { min = 0xff5078c8; max = 0xff96ffff }

(* People's skin, red hair and orange clothes: more vivid than a Garganacl's
   joints or a Scream Tail, redder than a Dugtrio. *)
let skin = filter { min = 0xff03555a; max = 0xff0cffff }
let filters = [ warm; pink_low; pink_high; pale; crystal_light; yellow; skin ]
let found_by colours (b : Wire.Blob_find.blob) = List.mem b.filter colours
let is_warm = found_by [ 0 ]
let is_yellow = found_by [ 5 ]
let is_pink = found_by [ 1; 2 ]
let is_pale = found_by [ 3 ]
let is_light = found_by [ 4 ]
let is_skin = found_by [ 6 ]
let min_area = 200.
let margin = 12.
let under_share = 0.15
let picture = { left = 0.; top = 0.; right = 1920.; bottom = 1080. }

let search =
  Wire.Blob_find.params ~hsv:true ~ground:([ stone ], margin)
    ~ground_under:under_share ~filters ~min_area ()

let beside lights b =
  List.filter
    (fun light -> touch (box_around b []) (box_around light []))
    lights

(* The vivid light that touches a crystal's face or its colours, over their own
   size. *)
type crystal_light = { on_face : float; on_colours : float }

let most_light = { on_face = 0.2; on_colours = 0.5 }

let is_crystal lights b =
  let most = if is_pale b then most_light.on_face else most_light.on_colours in
  pixels_of_all (beside lights b) > most *. pixels b

(* What starts below this is the dust the player's feet throw up, or their
   shoes. *)
let dust_top = 850.

(* The player's hair, pack and arms, wherever a turn of the camera has them. *)
let player = { left = 735.; right = 1220.; top = 500.; bottom = 1000. }
let widest_of_player = 160.

let of_player b =
  let middle = (b.left +. b.right) /. 2. in
  width b < widest_of_player
  && middle > player.left && middle < player.right && b.top >= player.top

let counts lights (b : Wire.Blob_find.blob) =
  (not (is_light b || is_yellow b || is_skin b))
  && usable Taller_than_letters b
  && (not (of_player (box_around b [])))
  && not (is_crystal lights b)

type shape = {
  box : box;
  pieces : Wire.Blob_find.blob list;
  solid : float;  (** its pixels over its box's *)
  stands : float;
      (** the share of its feet with stone right under them, or cut off by the
          picture *)
  light : float;  (** the vivid light touching it, over its pixels *)
  yellow : float;  (** the yellow touching it, over the warm touching it *)
  skin : float;  (** the skin in its box, over the box *)
}

let feet_share = 0.25

(* A thing this near the picture's edge is cut off by it. *)
let side = 12.

let stands box pieces =
  let is_foot (b : Wire.Blob_find.blob) =
    b.y +. b.h >= box.bottom -. (feet_share *. height box)
  in
  let feet = List.filter is_foot pieces in
  let across f = List.fold_left (fun sum b -> sum +. f b) 0. feet in
  let on_ground (b : Wire.Blob_find.blob) =
    if b.y +. b.h > picture.bottom -. side then 1.
    else Option.value ~default:0. b.ground
  in
  across (fun b -> b.w *. on_ground b) /. Float.max 1. (across (fun b -> b.w))

let touching box colour blobs =
  List.filter (fun b -> colour b && touch box (box_around b [])) blobs
  |> pixels_of_all

let shape_around blobs first rest =
  let pieces = first :: rest in
  let box = box_around first rest in
  let all = pixels_of_all pieces in
  let warm = touching box is_warm blobs in
  let skin = List.filter (fun b -> is_skin b && inside box b) blobs in
  {
    box;
    pieces;
    solid = all /. (width box *. height box);
    stands = stands box pieces;
    light = touching box is_light blobs /. all;
    yellow = touching box is_yellow blobs /. Float.max 1. warm;
    skin = pixels_of_all skin /. (width box *. height box);
  }

let shape_of blobs = function
  | [] -> None
  | first :: rest -> Some (shape_around blobs first rest)

let share colour (s : shape) =
  pixels_of_all (List.filter colour s.pieces) /. pixels_of_all s.pieces

let heights = { low = 24.; high = 800. }

(* The walls and what hangs from the roof end above this. *)
let least_bottom = 225.

type least = { solid : float; stands : float }

let least = { solid = 0.25; stands = 0.5 }

(* A Garganacl can be all pale too. Falling water and a lit wall come down from
   the picture's top, and a crystal's splinters are short or lit. *)
type pale_thing = {
  share : float;
  least_height : float;
  least_top : float;
  most_light : float;
}

let pale_thing =
  { share = 0.97; least_height = 86.; least_top = 150.; most_light = 0.05 }

let is_pale_thing (s : shape) =
  share is_pale s > pale_thing.share
  && (height s.box < pale_thing.least_height
     || s.box.top < pale_thing.least_top
     || s.light > pale_thing.most_light)

(* A station's grey door stands between yellowish posts; a Garganacl's joints are
   brown. *)
type door = { pale : float; yellow : float }

let door = { pale = 0.9; yellow = 0.9 }

let is_door (s : shape) =
  share is_pale s > door.pale
  && s.yellow > door.yellow
  && height s.box > pale_thing.least_height

(* A crystal shines in every colour at once. *)
type shine = { of_each : float; light : float }

let shine = { of_each = 0.05; light = 0.03 }

(* The bar of an alert mark, which can stand before the Pokémon it is over. *)
let is_mark (b : Wire.Blob_find.blob) = is_pink b && b.h > 2. *. b.w

let shines (s : shape) =
  share is_warm s >= shine.of_each
  && share (fun b -> is_pink b && not (is_mark b)) s >= shine.of_each
  && s.light > shine.light

(* Twice as tall as wide: a person, an alert mark or a crystal's splinter. What
   the picture's side cuts off can be any shape. *)
let slender = 2.

let is_slender { box; _ } =
  height box > slender *. width box
  && box.left > side
  && box.right < picture.right -. side

(* The most seen on a Pokémon that stands alone, all of it in the picture, is a
   near Dugtrio's 0.035. *)
let least_skin = 0.05
let is_person (s : shape) = s.skin >= least_skin || is_slender s

let is_pokemon (s : shape) =
  within heights (height s.box)
  && s.box.bottom >= least_bottom
  && s.box.top < dust_top && s.solid >= least.solid && s.stands >= least.stands
  && (not (is_pale_thing s))
  && (not (is_door s))
  && (not (shines s))
  && not (is_person s)

let sighting_of ({ box; stands; _ } : shape) : Overworld_pokemon.sighting =
  { x = box.left; y = box.top; w = width box; h = height box; grass = stands }

let pokemon found =
  let lights = List.filter is_light found in
  List.filter (counts lights) found
  |> joined
  |> List.filter_map (shape_of found)
  |> List.filter is_pokemon |> List.map sighting_of

let area : Standout_pokemon.area =
  { id = "sv.cave_pokemon"; search; pokemon; doubtful = (fun _ -> []) }
