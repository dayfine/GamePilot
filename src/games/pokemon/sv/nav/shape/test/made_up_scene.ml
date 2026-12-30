(* Ground made up for the tests, and how its points shift between two pictures
   of a camera that follows a running player. It is laid out in the newer view,
   and each picture is drawn from where its camera stands: nothing here comes
   from the code under test. *)
open Sv_ground_shape

let step = 4
let cols = 80
let rows = 45
let focal = 210.
let dt_ms = 200.

(* How far the player runs in that time, at the pace the reader takes. *)
let ran = 0.194

(* The camera, from the player's feet. *)
let behind = 0.68
let height = 0.49
let radians deg = deg *. Float.pi /. 180.
let dip = radians 20.

type stand = {
  right : float;
  ahead : float;
  heading : float;  (** to the right *)
  tilt : float;  (** down *)
}
(** Where a player stands and how the camera behind looks, in radians, from the
    player in the newer picture and the way that one looks. *)

(* The older picture's, for a player who ran straight on. *)
let straight = { right = 0.; ahead = -.ran; heading = 0.; tilt = dip }

(* Where that camera stands, right and ahead of the newer picture's player. *)
let camera_of s =
  (s.right -. (behind *. sin s.heading), s.ahead -. (behind *. cos s.heading))

type rock = { from : float; until : float; ahead : float }
(** A wall across the newer view, from its left to its right end. *)

(* The ground rises from [foot] ahead on, half as high as it goes far: level
   ground, to a player who still runs down the slope before it. *)
let climb = 0.5

type ray = { across : float; down : float; along : float }
(** A way from the camera on level axes, one focal length deep in its view. *)

let rising ray flat foot =
  let up = ray.down +. (climb *. ray.along) in
  if up <= 0. then flat
  else Float.min flat ((height +. (climb *. (foot +. behind))) /. up)

(* How deep the scene lies along this ray: the ground, or a rock before it. *)
let depth ?foot rocks ray =
  let flat = if ray.down > 0.02 then height /. ray.down else 40. in
  let ground = Option.fold ~none:flat ~some:(rising ray flat) foot in
  List.fold_left
    (fun depth { from; until; ahead } ->
      let at = (ahead +. behind) /. ray.along in
      let right = ray.across *. at in
      if right >= from && right <= until then Float.min depth at else depth)
    ground rocks

(* Where this point, from the newer camera on level axes, stands in the older
   picture. *)
let in_older older (right, down, along) =
  let old_right, old_ahead = camera_of older in
  let right = right -. old_right and ahead = along -. behind -. old_ahead in
  let c = cos older.heading and s = sin older.heading in
  let side = (right *. c) -. (ahead *. s)
  and far = (right *. s) +. (ahead *. c) in
  let ct = cos older.tilt and st = sin older.tilt in
  let deep = (down *. st) +. (far *. ct) in
  ( (side /. deep *. focal) +. 160.,
    (((down *. ct) -. (far *. st)) /. deep *. focal) +. 90. )

let shift ?foot ~tilt older ~rocks i : Seen_points.shift =
  let u = float_of_int ((step / 2) + (step * (i mod cols)))
  and v = float_of_int ((step / 2) + (step * (i / cols))) in
  let y = (v -. 90.) /. focal in
  let ray =
    {
      across = (u -. 160.) /. focal;
      down = (y *. cos tilt) +. sin tilt;
      along = cos tilt -. (y *. sin tilt);
    }
  in
  let deep = depth ?foot rocks ray in
  let old_u, old_v =
    in_older older (ray.across *. deep, ray.down *. deep, ray.along *. deep)
  in
  { dx = old_u -. u; dy = old_v -. v; miss = 0. }

let shifts ?(older = straight) ?(tilt = dip) ?(t_ms = 1000.) ?foot rocks :
    Seen_points.shifts =
  {
    taken_ms = t_ms;
    since_ms = dt_ms;
    step;
    cols;
    shifts = Array.init (cols * rows) (shift ?foot ~tilt older ~rocks);
  }

let rock_beside = { from = 0.6; until = 3.; ahead = 1.5 }
