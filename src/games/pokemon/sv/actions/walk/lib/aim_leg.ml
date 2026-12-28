module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = {
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  hold_forward : hold_ms:int -> int;
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
  reads : Walk_reads.game_steps;
}

type leg = {
  walk : string;
  point : Leg.waypoint;
  prev : Leg.point;
  confirm : bool;
  last : bool;
}

type outcome =
  | Arrived of Leg.point
  | Cut of {
      at : Leg.point;
      interrupt : Sv_actions.Walk_interrupt.t;
      tries : int;
    }

(* How near its pin a confirm's read arrives: the point's stop radius, this at
   least (the map read repeats to a few px, a hold's end to more). *)
let arrive_least_px = 12.
let arrive_px (p : Leg.waypoint) = Float.max arrive_least_px p.stop_radius

(* A read under this from its hold's start is a ride that did not move, held
   against a rock or a ledge. *)
let stuck_px = 4.

(* How far at most a stuck ride backs toward the last point before it aims
   again, to come at the pin off the obstacle. *)
let back_px = 20.
let max_tries = 16

(* A leg the map does not read along is searched this wide around its start:
   the ride went elsewhere. *)
let wide_px = 120.
let ms_per_s = 1000.
let text p = Walk_reads.point_text (Some p)

let failure code leg detail =
  Engine_run.Failure.cause code
    (Printf.sprintf "SV %s: %s %s" leg.walk leg.point.name detail)

let hold_ms (physics : Stick_walk.Move_physics.t) ~px =
  int_of_float (px /. physics.speed *. ms_per_s)

(* One straight hold from [from] toward [toward], [px] long, logged as
   [what]: its reckoned end and whether it was held in full. *)
let hold steps physics ~what ~from ~toward ~px =
  let heading = Leg.bearing from toward in
  let hold_ms = hold_ms physics ~px in
  steps.reads.log
    (Printf.sprintf "%s from %s, heading %.1f, hold %d ms." what (text from)
       heading hold_ms);
  let* () = steps.face ~heading_deg:heading in
  let held_ms = steps.hold_forward ~hold_ms in
  Ok
    ( Dead_reckoning.reckon physics from ~heading ~hold_ms:held_ms,
      held_ms >= hold_ms )

(* The map read between [a] and [b], then, when that finds nothing, wide
   around [around]. *)
let read_along steps a b ~around ~fallback =
  let* near =
    Walk_reads.map_check_between steps.reads a b
      ~fallback:"reading wider around the leg"
  in
  match near with
  | Some _ -> Ok near
  | None -> Walk_reads.map_check steps.reads ~around:(around, wide_px) ~fallback

(* A stuck ride backs toward the last point it reached, a short hold. *)
let back_off steps physics leg ~from =
  let px = Float.min back_px (Walk_reads.distance from leg.prev) in
  let what = leg.point.name ^ " back-off" in
  let* back, _ = hold steps physics ~what ~from ~toward:leg.prev ~px in
  Ok back

(* A confirm's read [q] off the pin: where the leg aims from next. *)
let missed steps physics leg ~from ~tries q =
  let name = leg.point.name in
  if tries >= max_tries then
    Error
      (failure "aim_not_reached" leg
         (Printf.sprintf "not reached in %d tries; at %s." tries (text q)))
  else if Walk_reads.distance q from < stuck_px then (
    steps.reads.log
      (Printf.sprintf "%s: stuck at %s; backing toward the last point." name
         (text q));
    back_off steps physics leg ~from:q)
  else (
    steps.reads.log
      (Printf.sprintf "%s: at %s, %.0f px off; aiming at it again." name
         (text q)
         (Walk_reads.distance q leg.point.pin));
    Ok q)

(* The map did not read a confirm's hold: the route's end must be read, a
   point on the way is taken at the hold's reckoned end. *)
let unread steps leg ~at =
  if leg.last then
    Error (failure "aim_end_unread" leg "(the route's end) was not read.")
  else (
    steps.reads.log
      (leg.point.name ^ " not read: the next leg aims from the hold's end.");
    Ok (Arrived at))

(* A full hold's end at [at]. The map is searched from [from], where the leg
   into the point started, to the pin: a ride a rock stopped short lies
   between. *)
let rec confirmed steps physics leg ~from ~at ~tries =
  let* read =
    read_along steps from leg.point.pin ~around:from
      ~fallback:"the leg's end is not read"
  in
  match read with
  | None -> unread steps leg ~at
  | Some q when Walk_reads.distance q leg.point.pin <= arrive_px leg.point ->
      steps.reads.log
        (Printf.sprintf "%s checked at %s: the next leg aims from there."
           leg.point.name (text q));
      Ok (Arrived q)
  | Some q ->
      let* again = missed steps physics leg ~from ~tries q in
      ride steps physics leg ~from:again ~tries:(tries + 1)

(* A battle can start as a full hold ends (a crowded cave): the screen is
   checked before a confirm opens the map. *)
and ride steps physics leg ~from ~tries =
  let pin = leg.point.pin in
  let px = Walk_reads.distance from pin in
  let what = leg.point.name ^ " aim" in
  let* at, full = hold steps physics ~what ~from ~toward:pin ~px in
  let* interrupt = steps.check_interrupt () in
  match interrupt with
  | Continue when full -> after_hold steps physics leg ~from ~at ~tries
  | _ -> Ok (Cut { at; interrupt; tries })

and after_hold steps physics leg ~from ~at ~tries =
  if leg.confirm then confirmed steps physics leg ~from ~at ~tries
  else Ok (Arrived at)

let after_battle steps leg ~at =
  let* read =
    read_along steps leg.prev leg.point.pin ~around:at
      ~fallback:"going on from the hold's reckoned end"
  in
  Ok (Option.value read ~default:at)
