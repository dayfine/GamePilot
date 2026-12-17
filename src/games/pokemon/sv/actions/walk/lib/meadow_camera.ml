type pokemon = { ahead : float; side : float }

type fit = {
  focal_px : float;  (** focal length, pixels of the 1920x1080 frame *)
  behind : float;  (** the camera behind the player, seconds of running *)
  pitch_deg : float;
  feet_row : float;  (** the player's feet's row *)
}

(* Fitted to tracks of Pokémon the player ran at (behind 1.9, pitch 16 at
   focal 1400); refitted at the measured focal to the same ranges, the feet's
   row kept, within 0.1 s. *)
let fit =
  {
    focal_px = Sv_rules.Camera_focal.full_hd_px;
    behind = 1.63;
    pitch_deg = 15.9;
    feet_row = 870.;
  }

let centre_x = 960.
let centre_y = 540.
let half_turn_deg = 180.
let radians deg = deg *. Float.pi /. half_turn_deg
let pitch = radians fit.pitch_deg

let height =
  fit.behind *. tan (pitch +. atan ((fit.feet_row -. centre_y) /. fit.focal_px))

(* A ray this close to level meets the ground too far off to place. *)
let min_dip = 0.02

(* How tall the colour of the smallest and of the tallest Pokémon of the meadow
   stands, in seconds of running (a Raichu's 0.8 m and a Girafarig's 1.5 m, the
   player running 5 m a second). *)
let shortest = 0.15
let tallest = 0.33

(* Where the feet's ray meets level ground, from the camera's foot, and how
   deep in the view; none for a ray that does not come down. *)
let on_level_ground v =
  let slope = (v -. centre_y) /. fit.focal_px in
  let dip = sin pitch +. (slope *. cos pitch) in
  if dip <= min_dip then None
  else
    let from_camera = height *. (cos pitch -. (slope *. sin pitch)) /. dip in
    Some (from_camera, (from_camera *. cos pitch) +. (height *. sin pitch))

(* A blob whose feet sit above the horizon or in the top third of the frame
   ([v < min_ground_feet_y], > 6 s away on level ground) is a high-flying
   Pokémon (e.g. Corviknight/Braviary) that needs time to descend before it
   can collide; ignore it instead of clamping it close onto the ground ahead. *)
let min_ground_feet_y = 360.

(* Run c's Girafarig on lower ground read 0.2 s ahead by its feet at 5 s. *)
let ground_position (s : Sv_readers.Meadow_pokemon.sighting) =
  let u, v = Sv_readers.Meadow_pokemon.feet s in
  if v < min_ground_feet_y then None
  else
    let nearest = fit.focal_px *. shortest /. s.h
    and farthest = fit.focal_px *. tallest /. s.h in
    let place ~from_camera ~depth =
      Some
        {
          ahead = from_camera -. fit.behind;
          side = (u -. centre_x) *. depth /. fit.focal_px;
        }
    in
    match on_level_ground v with
    | None -> None
    | Some (from_camera, depth) ->
        let kept = Float.min farthest (Float.max nearest depth) in
        place ~from_camera:(from_camera *. kept /. depth) ~depth:kept
