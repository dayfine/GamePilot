(* Each hold aims [step_px] ahead on the line ({!Steady_fix} says where the
   ride is) and is sized at the ride's speed at the steady tilt. The left
   stick points it off the camera's heading, as a player would, so the camera
   never turns (unless the N does not read). A hold never aims past the next
   point, so a short leg round a signpost is ridden, not cut. A hold that
   moves nothing steps aside; one with no fix after it, a few blind steps. *)

module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = {
  ride_slowly : stick_deg:float -> hold_ms:int -> int;
  on_land : Leg.point -> bool option;
  read_heading : unit -> float option;
}

type points = { names : string list; steps : game_steps }

let tilt = 1.0

(* The ride's speed at [tilt]: the median of 105 steady holds of 400 ms or
   more, IQR 4.4 to 6.1 px/s; 5.4 for holds of 1 s or more. *)
let tilt_speed = 13.3
let step_px = 70.

(* The hold budget counts on a quarter step a hold: holds sized at
   [tilt_speed] cover about their aim, but the last holds onto each point are
   short and a hold may be blocked. *)
let slowest_share = 0.25
let least_progress_px = step_px *. slowest_share
let spare_holds = 8

(* A hold meant to go [min_judged_px] or more whose fix lies within
   [stall_px] of where it began is blocked (a signpost, a rock); after
   [max_blocked] of them in a row, each with a step aside of at most
   [aside_px], the ride fails. *)
let stall_px = 2.
let min_judged_px = 6.
let max_blocked = 3
let aside_px = 8.

(* A steady point is passed within its own radius, or this if smaller: on a
   ridge the point is where to be. *)
let arrive_px = 6.

(* Holds are sized, and their ends reckoned, at [tilt_speed]. *)
let physics =
  { Map_walk.ride_physics with speed = tilt_speed; arrive_within = arrive_px }

let ms_per_s = 1000.

let aside_ms =
  int_of_float (Float.round (aside_px /. physics.speed *. ms_per_s))

type ride = {
  walk : Map_walk.game_steps;
  steps : game_steps;
  name : string;
  route : Route_course.t;
  waypoints : Leg.waypoint array;
  stretch : Steady_fix.stretch;
  camera : float option ref;
}

let log r line = r.walk.log ("SV " ^ r.name ^ ": steady: " ^ line)
let point_text p = Walk_reads.point_text (Some p)

(* The point a hold aims at: [step_px] ahead on the line, but never past the
   next point to pass, so a short leg (round a signpost) is ridden, not cut. *)
let aim r k pos =
  let pin = r.waypoints.(k).pin in
  if Walk_reads.distance pos pin <= step_px then pin
  else Route_course.ahead r.route k pos ~ahead_px:step_px

(* The next hold from [pos]: toward the point it aims at. The heading, the
   px it covers and the ms held. *)
let hold_toward ?(most_px = step_px) (pos : Leg.point) (target : Leg.point) =
  let px = Float.min most_px (Walk_reads.distance pos target) in
  let ms = px /. physics.speed *. ms_per_s in
  (Leg.bearing pos target, px, int_of_float (Float.round ms))

let log_hold r k pos target ~heading ~hold_ms =
  log r
    (Printf.sprintf "toward %s from %s -> %s, heading %.1f, hold %d ms."
       r.waypoints.(k).name (point_text pos) (point_text target) heading hold_ms)

let full_turn_deg = 360.

(* With no fix after a hold, a few short steps on the reckoned position,
   all of them together within a ridge's misread patch
   (icons on the minimap). *)
type blind = { most_px : float; most_steps : int }

let blind = { most_px = 10.; most_steps = 3 }

(* [deg] turned into 0 to under 360, clockwise. *)
let clockwise_deg deg =
  Float.rem (Float.rem deg full_turn_deg +. full_turn_deg) full_turn_deg

(* A hold toward the compass [heading]: the stick that far off the camera's
   heading; with no N to read, the camera turned there and the stick
   forward. The ms held. *)
let hold_along r ~heading ~hold_ms =
  let read = r.steps.read_heading () in
  (* The camera turns only when we turn it: a hidden N (an objective marker
     on it) keeps the last heading read. *)
  let known = match read with Some _ -> read | None -> !(r.camera) in
  if Option.is_none read && Option.is_some known then
    log r "the N is hidden: the camera is where it was last read.";
  r.camera := known;
  match known with
  | Some camera ->
      let stick_deg = clockwise_deg (heading -. camera) in
      log r
        (Printf.sprintf "camera %.1f, stick %.1f deg off it." camera stick_deg);
      Ok (r.steps.ride_slowly ~stick_deg ~hold_ms)
  | None ->
      let* () = Map_walk.face r.walk ~heading_deg:heading in
      r.camera := Some heading;
      Ok (r.steps.ride_slowly ~stick_deg:0. ~hold_ms)

type progress = {
  passed : int;
  holds_left : int;
  resumes : int;
  blocked : int;  (** blocked holds in a row *)
  blind : int;  (** blind steps in a row *)
}

(* After a hold that moves, the next fix is checked against where it began
   ([Moved_from]); after a step aside it is not. *)
type stall_check = Moved_from of Leg.point * float | Unchecked

let blocked_failure r pos =
  Engine_run.Failure.cause "steady_blocked"
    (Printf.sprintf
       "SV %s: blocked at %s, %d holds in a row moved nothing despite stepping \
        aside. Reload; the plan may need a point round the obstacle."
       r.name (point_text pos) (max_blocked + 1))

let rec go r pos (at : progress) =
  let passed = Route_course.passed r.route at.passed pos in
  if passed >= Route_course.points r.route then Ok (pos, false)
  else if at.holds_left <= 0 then
    Error
      (Map_walk_failure.off_target ~name:r.name r.waypoints.(passed) (Some pos))
  else
    let target = aim r passed pos in
    let heading, px, hold_ms = hold_toward pos target in
    log_hold r passed pos target ~heading ~hold_ms;
    let* held_ms = hold_along r ~heading ~hold_ms in
    let near : Steady_fix.near =
      {
        hint = Dead_reckoning.reckon physics pos ~heading ~hold_ms:held_ms;
        last = Some pos;
        reach = px;
      }
    in
    let* intr = r.walk.check_interrupt () in
    let check =
      if Walk_reads.distance pos target >= min_judged_px then
        Moved_from (pos, heading)
      else Unchecked
    in
    after_hold r pos near ~check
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
    let near : Steady_fix.near =
      {
        hint = Dead_reckoning.reckon physics pos ~heading:side ~hold_ms:held_ms;
        last = Some pos;
        reach = aside_px;
      }
    in
    let* intr = r.walk.check_interrupt () in
    after_hold r pos near ~check:Unchecked at intr

and after_fix r next ~check at =
  match check with
  | Moved_from (pos, heading) when Walk_reads.distance pos next <= stall_px ->
      step_aside r next ~heading at
  | Moved_from _ -> go r next { at with blocked = 0 }
  | Unchecked -> go r next at

and after_hold r pos near ~check at = function
  | Map_walk.Talk_started | Battle_started -> Ok (pos, true)
  | Battle_over when at.resumes >= Map_walk.max_resumes ->
      Error
        (Map_walk_failure.interrupted ~name:r.name r.waypoints.(at.passed)
           ~resumes:at.resumes)
  | Battle_over ->
      let* pos = Steady_fix.fix r.stretch near in
      go r pos { at with resumes = at.resumes + 1; blocked = 0 }
  | Continue -> (
      match Steady_fix.fix r.stretch near with
      | Ok next -> after_fix r next ~check { at with blind = 0 }
      | Error (c : Engine_run.Failure.cause)
        when c.code = "steady_no_fix" && at.blind < blind.most_steps ->
          blind_step r near at
      | Error c -> Error c)

(* No two reads agree: one short step from the reckoned position toward the
   point it aims at, then read again, as far from the last fix as all the
   holds since could carry the ride. *)
and blind_step r (near : Steady_fix.near) at =
  let reckoned = near.hint in
  let at = { at with blind = at.blind + 1 } in
  let k =
    min
      (Route_course.passed r.route at.passed reckoned)
      (Route_course.points r.route - 1)
  in
  let target = aim r k reckoned in
  let heading, px, hold_ms =
    hold_toward ~most_px:blind.most_px reckoned target
  in
  log r
    (Printf.sprintf
       "no fix; blind step %d of %d from the reckoned %s, heading %.1f, hold \
        %d ms."
       at.blind blind.most_steps (point_text reckoned) heading hold_ms);
  let* held_ms = hold_along r ~heading ~hold_ms in
  let near =
    {
      near with
      hint = Dead_reckoning.reckon physics reckoned ~heading ~hold_ms:held_ms;
      reach = near.reach +. px;
    }
  in
  let* intr = r.walk.check_interrupt () in
  after_hold r reckoned near ~check:Unchecked { at with passed = k } intr

let holds_for route from =
  let px =
    Route_course.length_px route (Route_course.nearest_segment route from) from
  in
  int_of_float (Float.ceil (px /. least_progress_px)) + spare_holds

let ride walk steps ~name ~prev ~from waypoints =
  let route = Route_course.make ~physics ~prev waypoints in
  let stretch : Steady_fix.stretch =
    { walk; on_land = steps.on_land; name; route }
  in
  let r =
    {
      walk;
      steps;
      name;
      route;
      waypoints = Array.of_list waypoints;
      stretch;
      camera = ref None;
    }
  in
  log r
    (Printf.sprintf "%d points from %s." (List.length waypoints)
       (point_text from));
  let* pos =
    Steady_fix.fix r.stretch { hint = from; last = None; reach = 0. }
  in
  go r pos
    {
      passed = Route_course.nearest_segment route pos;
      holds_left = holds_for route pos;
      resumes = 0;
      blocked = 0;
      blind = 0;
    }
