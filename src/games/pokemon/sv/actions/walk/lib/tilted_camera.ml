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
    behind = Sv_nav.Point_map_place.camera_behind ~tilt;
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

(* The height taken for one whose feet stand above the horizon, a Venomoth's and
   a Girafarig's 1.5 m: it flies or stands on a slope, so only its size tells
   how far off it is. *)
let usual = 0.2

(* Where the feet's ray meets level ground, from the camera's foot, and how
   deep in the view; none for a ray that does not come down. *)
let on_level_ground view v =
  let pitch = radians view.pitch_deg and slope = (v -. centre_y) /. focal_px in
  let dip = sin pitch +. (slope *. cos pitch) in
  if dip <= min_dip then None
  else
    let depth = view.height /. dip in
    Some (depth *. (cos pitch -. (slope *. sin pitch)), depth)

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

(* On lower ground the feet read much too near: the size bounds the depth. *)
let ground_position ~tilt (s : Sv_readers.Overworld_pokemon.sighting) =
  let view = view ~tilt and u, v = Sv_readers.Overworld_pokemon.feet s in
  let nearest = focal_px *. shortest /. s.h
  and farthest = focal_px *. tallest /. s.h in
  let place ~from_camera ~depth =
    Some
      {
        ahead = from_camera -. view.behind;
        side = (u -. centre_x) *. depth /. focal_px;
      }
  in
  match on_level_ground view v with
  | None ->
      let depth = focal_px *. usual /. s.h in
      place ~from_camera:(depth *. cos (radians view.pitch_deg)) ~depth
  | Some (from_camera, depth) ->
      let by_size = focal_px *. usual /. s.h and dip = view.height /. depth in
      let depth_read = nearer_by_size ~dip ~by_feet:depth ~by_size in
      let kept = Float.min farthest (Float.max nearest depth_read) in
      place ~from_camera:(from_camera *. kept /. depth) ~depth:kept

let on_ground ~tilt (u, v) =
  let view = view ~tilt in
  let place (from_camera, depth) =
    {
      ahead = from_camera -. view.behind;
      side = (u -. centre_x) *. depth /. focal_px;
    }
  in
  Option.map place (on_level_ground view v)

let at_depth ~tilt u depth =
  let view = view ~tilt in
  {
    ahead = (depth *. cos (radians view.pitch_deg)) -. view.behind;
    side = (u -. centre_x) *. depth /. focal_px;
  }
