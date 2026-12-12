(* A read off the line or in the sea is never a position, minimap or map
   check: the ride moves only from two agreeing reads on the line. Each hold
   aims [step_px] ahead on the line and is sized at the full ride's speed, so
   it covers at most [step_px] whatever the tilt does. The left stick points
   the hold off the camera's heading, as a player would, so the camera never
   turns (unless the N does not read). A hold never aims past the next point,
   so a short leg round a signpost is ridden, not cut. A hold that moves
   nothing steps aside before the ride goes on. *)

module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = {
  ride_slowly : stick_deg:float -> hold_ms:int -> int;
  on_land : Leg.point -> bool option;
  read_heading : unit -> float option;
}

type points = { names : string list; steps : game_steps }

(* TODO: calibrate on the console: the ride's speed at this tilt. *)
let tilt = 0.5
let step_px = 20.
let band_px = 12.
let agree_px = 6.
let reads_per_fix = 8

(* The fix's reads: map checks third and seventh, so that one standing
   misread on the minimap meets a reader of its own. *)
let map_check_at = [ 3; 7 ]

(* Map check reads within this of the hint (the ride stands). *)
let map_check_radius_px = 40.

(* The fewest px a hold is counted on to cover, for the stretch's hold
   budget: a quarter of a step, should the tilt slow the ride that much. *)
let slowest_share = 0.25
let least_progress_px = step_px *. slowest_share
let spare_holds = 8

(* A hold whose fix lies within this of the fix before it moved nothing:
   something the map does not show (a signpost, a rock) is in the way. *)
let stall_px = 2.

(* Only a hold meant to go this far is judged: at a slower tilt a shorter
   one may move less than [stall_px] and still be free. *)
let min_judged_px = 6.

(* A steady point is passed within its own radius, or this if smaller, not
   the full ride's wider arrival: on a ridge the point is where to be. *)
let arrive_px = 3.

(* Blocked holds in a row, each followed by a step aside, before the ride
   fails rather than press on. *)
let max_blocked = 3

(* A step aside: a short hold sized at the full ride's speed, so it goes at
   most this far, about two thirds of it across the ridge. *)
let aside_px = 8.

(* Holds are sized at the full ride's speed: at the reduced tilt they cover
   less, never more. *)
let physics = Map_walk.ride_physics
let ms_per_s = 1000.

let aside_ms =
  int_of_float (Float.round (aside_px /. physics.speed *. ms_per_s))

type ride = {
  walk : Map_walk.game_steps;
  steps : game_steps;
  name : string;
  route : Route_course.t;
  waypoints : Leg.waypoint array;
}

let log r line = r.walk.log ("SV " ^ r.name ^ ": steady: " ^ line)
let point_text p = Walk_reads.point_text (Some p)

(* Why a read is no position: off the line, or in the sea. *)
let refused r (p : Leg.point) =
  let off = Route_course.off_route_px r.route p in
  if off > band_px then Some (Printf.sprintf "%.0f px off the route" off)
  else
    match r.steps.on_land p with
    | Some false -> Some "in the sea on the map"
    | Some true | None -> None

let read_on_map r ~hint =
  match r.walk.read_on_map ~around:(hint, map_check_radius_px) with
  | Ok p -> Ok (Some p)
  | Error (c : Engine_run.Failure.cause) when Walk_reads.stops_walk c.code ->
      Error c
  | Error c ->
      log r ("the map check failed (" ^ c.code ^ ").");
      Ok None

let read r ~hint i =
  if List.mem i map_check_at then read_on_map r ~hint
  else r.walk.read_position ~last:(Some hint)

let no_fix r ~hint =
  Engine_run.Failure.cause "steady_no_fix"
    (Printf.sprintf
       "SV %s: no two of %d reads near %s agree on the route's line; the ride \
        stays put rather than ride off it. Reload the save made at the \
        checkpoint's start and run it again."
       r.name reads_per_fix (point_text hint))

(* A read taken when it agrees with an earlier one taken. *)
let rec fix r ~hint ~taken i =
  if i > reads_per_fix then Error (no_fix r ~hint)
  else
    let* p = read r ~hint i in
    match p with
    | None ->
        r.walk.wait_ms Walk_reads.retry_wait_ms;
        fix r ~hint ~taken (i + 1)
    | Some p -> on_read r ~hint ~taken i p

and on_read r ~hint ~taken i p =
  match refused r p with
  | Some why ->
      log r (Printf.sprintf "read %s is %s: not a position." (point_text p) why);
      r.walk.wait_ms Walk_reads.retry_wait_ms;
      fix r ~hint ~taken (i + 1)
  | None when List.exists (fun q -> Walk_reads.distance p q <= agree_px) taken
    ->
      Ok p
  | None -> fix r ~hint ~taken:(p :: taken) (i + 1)

(* The point a hold aims at: [step_px] ahead on the line, but never past the
   next point to pass, so a short leg (round a signpost) is ridden, not cut. *)
let aim r k pos =
  let pin = r.waypoints.(k).pin in
  if Walk_reads.distance pos pin <= step_px then pin
  else Route_course.ahead r.route k pos ~ahead_px:step_px

(* The next hold from [pos]: toward the point it aims at. *)
let hold_toward (pos : Leg.point) (target : Leg.point) =
  let px = Float.min step_px (Walk_reads.distance pos target) in
  let ms = px /. physics.speed *. ms_per_s in
  (Leg.bearing pos target, int_of_float (Float.round ms))

let log_hold r k pos target ~heading ~hold_ms =
  log r
    (Printf.sprintf "toward %s from %s -> %s, heading %.1f, hold %d ms."
       r.waypoints.(k).name (point_text pos) (point_text target) heading hold_ms)

let full_turn_deg = 360.

(* [deg] turned into 0 to under 360, clockwise. *)
let clockwise_deg deg =
  Float.rem (Float.rem deg full_turn_deg +. full_turn_deg) full_turn_deg

(* A hold toward the compass [heading]: the stick that far off the camera's
   heading; with no N to read, the camera turned there and the stick
   forward. The ms held. *)
let hold_along r ~heading ~hold_ms =
  match r.steps.read_heading () with
  | Some camera ->
      let stick_deg = clockwise_deg (heading -. camera) in
      log r
        (Printf.sprintf "camera %.1f, stick %.1f deg off it." camera stick_deg);
      Ok (r.steps.ride_slowly ~stick_deg ~hold_ms)
  | None ->
      let* () = Map_walk.face r.walk ~heading_deg:heading in
      Ok (r.steps.ride_slowly ~stick_deg:0. ~hold_ms)

type progress = {
  passed : int;
  holds_left : int;
  resumes : int;
  blocked : int;  (** blocked holds in a row *)
}

(* After a hold that moves, the next fix is checked against where it began
   ([Moved_from]); after a step aside it is not. *)
type stall_check = Moved_from of Leg.point * float | Unchecked

let blocked_failure r pos =
  Engine_run.Failure.cause "steady_blocked"
    (Printf.sprintf
       "SV %s: the steady ride is blocked at %s: %d holds in a row \
        moved         nothing, each followed by a step aside. Reload the save \
        made at the         checkpoint's start; the plan may need a point \
        around what is in the         way."
       r.name (point_text pos) (max_blocked + 1))

let rec go r pos (at : progress) =
  let passed = Route_course.passed r.route at.passed pos in
  if passed >= Route_course.points r.route then Ok (pos, false)
  else if at.holds_left <= 0 then
    Error
      (Map_walk_failure.off_target ~name:r.name r.waypoints.(passed) (Some pos))
  else
    let target = aim r passed pos in
    let heading, hold_ms = hold_toward pos target in
    log_hold r passed pos target ~heading ~hold_ms;
    let* held_ms = hold_along r ~heading ~hold_ms in
    let hint = Dead_reckoning.reckon physics pos ~heading ~hold_ms:held_ms in
    let* intr = r.walk.check_interrupt () in
    let check =
      if Walk_reads.distance pos target >= min_judged_px then
        Moved_from (pos, heading)
      else Unchecked
    in
    after_hold r pos ~hint ~check
      { at with passed; holds_left = at.holds_left - 1 }
      intr

(* Blocked: step aside, left and right in turn ({!Sidestep.heading}). *)
and step_aside r pos ~heading at =
  let at = { at with blocked = at.blocked + 1 } in
  if at.blocked > max_blocked then Error (blocked_failure r pos)
  else
    let side = Sidestep.heading ~heading ~correction:(at.blocked - 1) in
    log r
      (Printf.sprintf
         "the hold from %s moved nothing (blocked %d of %d); stepping aside to \
          %.0f deg."
         (point_text pos) at.blocked max_blocked side);
    let* held_ms = hold_along r ~heading:side ~hold_ms:aside_ms in
    let hint =
      Dead_reckoning.reckon physics pos ~heading:side ~hold_ms:held_ms
    in
    let* intr = r.walk.check_interrupt () in
    after_hold r pos ~hint ~check:Unchecked at intr

and after_fix r next ~check at =
  match check with
  | Moved_from (pos, heading) when Walk_reads.distance pos next <= stall_px ->
      step_aside r next ~heading at
  | Moved_from _ -> go r next { at with blocked = 0 }
  | Unchecked -> go r next at

and after_hold r pos ~hint ~check at = function
  | Map_walk.Talk_started | Battle_started -> Ok (pos, true)
  | Battle_over when at.resumes >= Map_walk.max_resumes ->
      Error
        (Map_walk_failure.interrupted ~name:r.name r.waypoints.(at.passed)
           ~resumes:at.resumes)
  | Battle_over ->
      let* pos = fix r ~hint ~taken:[] 1 in
      go r pos { at with resumes = at.resumes + 1; blocked = 0 }
  | Continue ->
      let* next = fix r ~hint ~taken:[] 1 in
      after_fix r next ~check at

let holds_for route from =
  let px =
    Route_course.length_px route (Route_course.nearest_segment route from) from
  in
  int_of_float (Float.ceil (px /. least_progress_px)) + spare_holds

let ride walk steps ~name ~prev ~from waypoints =
  let route =
    Route_course.make
      ~physics:{ physics with arrive_within = arrive_px }
      ~prev waypoints
  in
  let r = { walk; steps; name; route; waypoints = Array.of_list waypoints } in
  log r
    (Printf.sprintf "%d points from %s." (List.length waypoints)
       (point_text from));
  let* pos = fix r ~hint:from ~taken:[] 1 in
  go r pos
    {
      passed = Route_course.nearest_segment route pos;
      holds_left = holds_for route pos;
      resumes = 0;
      blocked = 0;
    }
