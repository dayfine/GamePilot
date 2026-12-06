module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = {
  read_position :
    last:Leg.point option -> (Leg.point option, Engine_run.Failure.cause) result;
  wait_ms : int -> unit;
  log : string -> unit;
}

let implausible_reads = 3
let agree_px = 10.0
let retry_wait_ms = 250

let distance (a : Leg.point) (b : Leg.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let point_text = function
  | Some (p : Leg.point) -> Printf.sprintf "(%.1f, %.1f)" p.x p.y
  | None -> "none"

let implausible ~reach ~from pos =
  match (pos, from) with Some p, Some f -> distance p f > reach | _ -> false

let agrees a b =
  match (a, b) with Some a, Some b -> distance a b <= agree_px | _ -> false

let log_misread steps ~from ~hold_ms ~reach (p : Leg.point option) =
  let d =
    match (p, from) with Some p, Some f -> distance p f | _ -> Float.nan
  in
  steps.log
    (Printf.sprintf
       "read %s is %.0f px from %s after a %d ms hold (at most %.0f): a \
        misread, reading again."
       (point_text p) d (point_text from) hold_ms reach)

let log_repeat steps pos =
  steps.log
    (Printf.sprintf "read %s again: the player is there, going on from it."
       (point_text pos))

let read_near steps ~reach ~from ~hold_ms =
  let rec go left previous =
    let* pos = steps.read_position ~last:from in
    if not (implausible ~reach ~from pos) then Ok pos
    else if agrees pos previous then (
      log_repeat steps pos;
      Ok pos)
    else (
      log_misread steps ~from ~hold_ms ~reach pos;
      if left = 0 then Ok None
      else (
        steps.wait_ms retry_wait_ms;
        go (left - 1) pos))
  in
  go implausible_reads None

let far_start_px = 200.0

let log_far_start steps (w : Leg.waypoint) (p : Leg.point) =
  steps.log
    (Printf.sprintf
       "first read %s is %.0f px from %s: a misread, reading again near it."
       (point_text (Some p)) (distance p w.pin) w.name)

let rec start_read_left steps (w : Leg.waypoint) ~left ~last =
  let* pos = steps.read_position ~last in
  match pos with
  | Some p when distance p w.pin > far_start_px ->
      log_far_start steps w p;
      if left = 0 then Ok None
      else start_read_left steps w ~left:(left - 1) ~last:(Some w.pin)
  | _ -> Ok pos

let start_read steps w ~last =
  start_read_left steps w ~left:implausible_reads ~last

let start_trust_px = 30.0

let start_at steps (start : Leg.point) =
  let* pos = steps.read_position ~last:(Some start) in
  match pos with
  | Some p when distance p start <= start_trust_px -> Ok (Some p)
  | _ ->
      steps.log
        (Printf.sprintf
           "first read %s is not by the plan's start %s; starting there."
           (point_text pos) (point_text (Some start)));
      Ok (Some start)
