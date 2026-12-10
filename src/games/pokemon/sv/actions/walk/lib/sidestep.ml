type game_steps = {
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  walk_forward : hold_ms:int -> unit;
  log : string -> unit;
}

(* A hold under [min_hold_px] is too short to tell a rock from a slow start;
   one that went under [stuck_share] of its length hit something. *)
let min_hold_px = 8.0
let stuck_share = 0.25

let stuck ~moved_px ~hold_px =
  hold_px >= min_hold_px && moved_px < stuck_share *. hold_px

(* Wide enough to clear a boulder's corner at ride speed, short enough
   (about 9 px at 13.3 px/s) to stay on the trail. *)
let side_deg = 50.0
let hold_ms = 700
let full_turn_deg = 360.0

let heading ~heading ~correction =
  let side = if correction mod 2 = 0 then -.side_deg else side_deg in
  Float.rem (heading +. side +. full_turn_deg) full_turn_deg

let step steps ~heading:h ~correction =
  let side = heading ~heading:h ~correction in
  steps.log
    (Printf.sprintf
       "the hold stopped short (a rock?); stepping aside to %.0f deg." side);
  Result.map
    (fun () -> steps.walk_forward ~hold_ms)
    (steps.face ~heading_deg:side)

let deg_per_rad = full_turn_deg /. (2. *. Float.pi)

(* Compass degrees clockwise from north, map y growing south. *)
let heading_to (a : Stick_walk.Map_leg.point) (b : Stick_walk.Map_leg.point) =
  let deg = Float.atan2 (b.x -. a.x) (a.y -. b.y) *. deg_per_rad in
  Float.rem (deg +. full_turn_deg) full_turn_deg
