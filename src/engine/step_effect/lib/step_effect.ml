type move =
  | Face of float
  | Walk of int
  | Walk_toward of float * int
  | Act of string
  | Wait of int

type point = { east : float; north : float }
type act = { name : string; facing : float; at : point }
type t = { moved : point; facing : float; acts : act list; time_ms : int }

let full_turn_deg = 360.
let half_turn_deg = 180.
let radians deg = deg *. Float.pi /. half_turn_deg

let walked heading ms p =
  let d = float_of_int ms in
  {
    east = p.east +. (d *. sin (radians heading));
    north = p.north +. (d *. cos (radians heading));
  }

let walk e heading ms =
  {
    e with
    moved = walked heading ms e.moved;
    facing = heading;
    time_ms = e.time_ms + ms;
  }

(* [acts] is kept newest first while playing. *)
let play e = function
  | Face heading -> { e with facing = heading }
  | Walk ms -> walk e e.facing ms
  | Walk_toward (heading, ms) -> walk e heading ms
  | Act name ->
      { e with acts = { name; facing = e.facing; at = e.moved } :: e.acts }
  | Wait ms -> { e with time_ms = e.time_ms + ms }

let of_moves ?(facing = 0.) moves =
  let start =
    { moved = { east = 0.; north = 0. }; facing; acts = []; time_ms = 0 }
  in
  let e = List.fold_left play start moves in
  { e with acts = List.rev e.acts }

let near ~epsilon a b = Float.abs (a -. b) <= epsilon

let same_heading ~epsilon a b =
  let d = Float.rem (Float.abs (a -. b)) full_turn_deg in
  near ~epsilon d 0. || near ~epsilon d full_turn_deg

let same_point ~epsilon a b =
  near ~epsilon a.east b.east && near ~epsilon a.north b.north

let same_act ~epsilon a b =
  String.equal a.name b.name
  && same_heading ~epsilon a.facing b.facing
  && same_point ~epsilon a.at b.at

let equal ~epsilon a b =
  same_point ~epsilon a.moved b.moved
  && same_heading ~epsilon a.facing b.facing
  && List.equal (same_act ~epsilon) a.acts b.acts
  && a.time_ms = b.time_ms

let point_text p = Printf.sprintf "(%.2f E, %.2f N)" p.east p.north

let act_text a =
  Printf.sprintf "  %s facing %.2f at %s" a.name a.facing (point_text a.at)

let to_string e =
  String.concat "\n"
    (Printf.sprintf "moved %s, facing %.2f, %d ms" (point_text e.moved) e.facing
       e.time_ms
    :: List.map act_text e.acts)
