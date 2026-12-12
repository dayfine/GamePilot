(* A read off the line, in the sea or farther from the last fix than the
   holds since could carry the ride is never a position, minimap or map
   check alike: a fix is two agreeing reads that are. *)

module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind
let band_px = 25.
let agree_px = 6.
let reads_per_fix = 3

(* Map checks third and seventh: a standing minimap misread meets another
   reader. *)
let map_check_at = [ 1; 2; 3 ]

(* Map check reads within this of the hint (the ride stands). *)
let map_check_radius_px = 40.

(* The speed's spread at the steady tilt (its IQR reaches 6.1 px/s, 2 px over
   a full step) and the reader's own (two reads agree within [agree_px]),
   rounded up. *)
let jump_slack_px = 10.

type stretch = {
  walk : Map_walk.game_steps;
  on_land : Leg.point -> bool option;
  name : string;
  route : Route_course.t;
}

type near = { hint : Leg.point; last : Leg.point option; reach : float }

let log s line = s.walk.log ("SV " ^ s.name ^ ": steady: " ^ line)
let point_text p = Walk_reads.point_text (Some p)

let jumped near (p : Leg.point) =
  match near.last with
  | Some last ->
      let d = Walk_reads.distance p last in
      if d > near.reach +. jump_slack_px then Some d else None
  | None -> None

(* Why a read is no position: off the line, too far from the last fix, or in
   the sea. *)
let refused s near ~on_map (p : Leg.point) =
  let off = Route_course.off_route_px s.route p in
  if off > band_px then Some (Printf.sprintf "%.0f px off the route" off)
  else
    match if on_map then None else jumped near p with
    | Some d -> Some (Printf.sprintf "%.0f px from the last fix" d)
    | None -> (
        match s.on_land p with
        | Some false -> Some "in the sea on the map"
        | Some true | None -> None)

let read_on_map s ~hint =
  match s.walk.read_on_map ~around:(hint, map_check_radius_px) with
  | Ok p -> Ok (Some p)
  | Error (c : Engine_run.Failure.cause) when Walk_reads.stops_walk c.code ->
      Error c
  | Error c ->
      log s ("the map check failed (" ^ c.code ^ ").");
      Ok None

let read s near i =
  if List.mem i map_check_at then read_on_map s ~hint:near.hint
  else s.walk.read_position ~last:(Some near.hint)

let no_fix s ~hint =
  Engine_run.Failure.cause "steady_no_fix"
    (Printf.sprintf
       "SV %s: no two of %d reads near %s agree on the route's line; the ride \
        stays put rather than ride off it. Reload the save made at the \
        checkpoint's start and run it again."
       s.name reads_per_fix (point_text hint))

(* A read taken when it agrees with an earlier one taken. *)
let rec fix_from s near ~taken i =
  if i > reads_per_fix then Error (no_fix s ~hint:near.hint)
  else
    let* p = read s near i in
    match p with
    | None ->
        s.walk.wait_ms Walk_reads.retry_wait_ms;
        fix_from s near ~taken (i + 1)
    | Some p -> on_read s near ~taken i p

(* A map check on the line and on land is a fix by itself: the minimap can
   misread the same spot again and again (its icons), the map does not. *)
and on_read s near ~taken i p =
  let on_map = List.mem i map_check_at in
  match refused s near ~on_map p with
  | None when on_map -> Ok p
  | Some why ->
      log s (Printf.sprintf "read %s is %s: not a position." (point_text p) why);
      s.walk.wait_ms Walk_reads.retry_wait_ms;
      fix_from s near ~taken (i + 1)
  | None when List.exists (fun q -> Walk_reads.distance p q <= agree_px) taken
    ->
      Ok p
  | None -> fix_from s near ~taken:(p :: taken) (i + 1)

let fix s near = fix_from s near ~taken:[] 1
