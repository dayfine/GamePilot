module Overworld_camera = Sv_avoid.Overworld_camera

type pokemon = Overworld_camera.pokemon = { ahead : float; side : float }
type view = { behind : float; height : float; pitch_deg : float }
type measured = { tilt : float; height : float }

let focal_px = Sv_rules.Camera_focal.full_hd_px

(* How high the camera stands over the player's feet, by its tilt: measured, so
   that a Pokémon placed by its feet reads equally tall at every distance. *)
let height_by_tilt =
  [
    { tilt = -10.; height = 0.11 };
    { tilt = 2.; height = 0.22 };
    { tilt = 12.; height = 0.36 };
    { tilt = 20.; height = 0.49 };
    { tilt = 30.; height = 0.71 };
    { tilt = 43.; height = 1.09 };
  ]

let between a b ~tilt =
  a.height +. ((tilt -. a.tilt) /. (b.tilt -. a.tilt) *. (b.height -. a.height))

let height_at tilt =
  let rec look = function
    | a :: _ when tilt <= a.tilt -> a.height
    | a :: (b :: _ as rest) ->
        if tilt < b.tilt then between a b ~tilt else look rest
    | [ last ] -> last.height
    | [] -> 0.
  in
  look height_by_tilt

let view ~tilt : view =
  {
    behind = Sv_place.Point_map_place.camera_behind ~tilt;
    height = height_at tilt;
    pitch_deg = tilt;
  }

let centre_x = 960.
let centre_y = 540.
let radians = Overworld_camera.radians

(* A ray this close to level meets the ground too far off to place. *)
let min_dip = 0.02

(* How tall the colour of the smallest and of the tallest Pokémon of the overworld
   stands, in seconds of running (a Raichu's 0.8 m and a Corviknight's 2.2 m
   with a wing up, the player running about 7.6 m a second). *)
let shortest = 0.1
let tallest = 0.34

(* The height taken for one whose feet's ray does not reach the ground, a
   Venomoth's and a Girafarig's 1.5 m: it flies or stands on a slope, so only its
   size tells how far off it is. *)
let usual = 0.2

(* How steeply a downhill falls: that of the lawn from Station 2 to the river,
   by how long the player took to come beside the Pokémon seen there. *)
let downhill_deg = 15.
let fall ~downhill = if downhill then tan (radians downhill_deg) else 0.

type met = {
  from_camera : float;  (** along the ground from the camera's foot *)
  depth : float;  (** how deep in the view *)
  dip : float;  (** how fast the ray nears the ground, by its depth *)
}

(* Where the feet's ray meets the ground, which falls by this share of the way
   and has the player on it; none for a ray that hardly nears it or not at all, or
   with the camera under that ground. *)
let meets_ground view ~fall v =
  let pitch = radians view.pitch_deg and slope = (v -. centre_y) /. focal_px in
  let along = cos pitch -. (slope *. sin pitch) in
  let dip = sin pitch +. (slope *. cos pitch) -. (fall *. along)
  and over = view.height -. (fall *. view.behind) in
  if dip <= min_dip || over <= 0. then None
  else
    let depth = over /. dip in
    Some { from_camera = depth *. along; depth; dip }

(* How far wrong each way of telling the distance is, as a share of it: the
   feet's ray by the tilt's error over its dip, the size by how unlike each other
   Pokémon are. *)
let tilt_error = 0.035
let size_error = 0.35

(* Down to this share of the feet's distance the size agrees with them: at this
   share it is the tallest Pokémon's, and a tall one is not pulled nearer. *)
let agrees = usual /. tallest

(* A flier's feet are no place on the ground: near the horizon their row hardly
   moves while it comes nearer. The size may only bring one nearer: a piece of a
   body is small too. *)
let nearer_by_size ~dip ~by_feet ~by_size =
  if by_size >= agrees *. by_feet then by_feet
  else
    let feet = Float.pow (dip /. tilt_error) 2.
    and size = Float.pow (1. /. size_error) 2. in
    let share = size /. (size +. feet) in
    by_feet *. Float.pow (by_size /. by_feet) share

let place (view : view) u ~from_camera ~depth =
  {
    ahead = from_camera -. view.behind;
    side = (u -. centre_x) *. depth /. focal_px;
  }

let on_ground ?(downhill = false) ~tilt (u, v) =
  let view = view ~tilt in
  meets_ground view ~fall:(fall ~downhill) v
  |> Option.map (fun { from_camera; depth; _ } ->
         place view u ~from_camera ~depth)

let at_depth ~tilt u depth =
  let view = view ~tilt in
  place view u ~from_camera:(depth *. cos (radians view.pitch_deg)) ~depth

(* On ground lower than taken the feet read much too near: the size bounds the
   depth. *)
let ground_position ?(downhill = false) ~tilt
    (s : Sv_readers.Overworld_pokemon.sighting) =
  let view = view ~tilt and u, v = Sv_readers.Overworld_pokemon.feet s in
  let nearest = focal_px *. shortest /. s.h
  and farthest = focal_px *. tallest /. s.h
  and by_size = focal_px *. usual /. s.h in
  match meets_ground view ~fall:(fall ~downhill) v with
  | None -> at_depth ~tilt u by_size
  | Some { from_camera; depth; dip } ->
      let depth_read = nearer_by_size ~dip ~by_feet:depth ~by_size in
      let kept = Float.min farthest (Float.max nearest depth_read) in
      place view u ~from_camera:(from_camera *. kept /. depth) ~depth:kept
