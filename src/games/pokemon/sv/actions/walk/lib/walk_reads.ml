module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type game_steps = {
  read_position :
    last:Leg.point option -> (Leg.point option, Engine_run.Failure.cause) result;
  read_on_map :
    around:Leg.point * float -> (Leg.point, Engine_run.Failure.cause) result;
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
    (Printf.sprintf "read %s again: checking on the map." (point_text pos))

(* Map pixels around the two spots a map check chooses between. *)
let between_slack_px = 25.0

let midpoint (a : Leg.point) (b : Leg.point) : Leg.point =
  { x = (a.x +. b.x) /. 2.; y = (a.y +. b.y) /. 2. }

(* A map screen that will not close stops the walk, and so does a spent
   map-check budget ({!Map_check_budget.per_walk}); any other failure leaves
   the overworld up, and the walk goes on as [fallback] says. *)
let map_stuck_code = "overworld_failed"
let budget_spent_code = "map_check_budget"
let stops_walk code = code = map_stuck_code || code = budget_spent_code

(* The map check's read of the player within [around]: [Ok None] when it
   fails with the overworld back, and the walk goes on as [fallback] says. *)
let map_check steps ~around ~fallback =
  match steps.read_on_map ~around with
  | Ok p ->
      steps.log
        (Printf.sprintf "the map check read %s: going on from it."
           (point_text (Some p)));
      Ok (Some p)
  | Error c when stops_walk c.code -> Error c
  | Error c ->
      steps.log
        (Printf.sprintf "the map check failed (%s); %s." c.code fallback);
      Ok None

(* Map pixels within reach of both [a] and [b]. *)
let around_both (a : Leg.point) (b : Leg.point) =
  (midpoint a b, (distance a b /. 2.) +. between_slack_px)

let map_check_between steps a b ~fallback =
  map_check steps ~around:(around_both a b) ~fallback

(* On featureless ground or at dusk the minimap can misread the same far spot
   again and again; a repeated jump stands only when the map check reads it.
   When the map does not read, the walk goes on as after an unread. *)
let repeated_jump steps ~from:(f : Leg.point) (p : Leg.point) =
  log_repeat steps (Some p);
  map_check_between steps f p ~fallback:"the repeated read is not taken"

type source = Minimap | Map_check

let read_near_from steps ~reach ~from ~hold_ms =
  let rec go left previous =
    let* pos = steps.read_position ~last:from in
    if not (implausible ~reach ~from pos) then Ok (pos, Minimap)
    else if agrees pos previous then
      match (pos, from) with
      | Some p, Some f ->
          Result.map (fun r -> (r, Map_check)) (repeated_jump steps ~from:f p)
      | _ -> Ok (pos, Minimap)
    else (
      log_misread steps ~from ~hold_ms ~reach pos;
      if left = 0 then Ok (None, Minimap)
      else (
        steps.wait_ms retry_wait_ms;
        go (left - 1) pos))
  in
  go implausible_reads None

(* One: a repeated jump's map check. *)
let read_near_map_checks = 1

let read_near steps ~reach ~from ~hold_ms =
  Result.map fst (read_near_from steps ~reach ~from ~hold_ms)

let agreeing_reads = 4

let agreed_read steps ~last =
  let rec go left previous =
    if left = 0 then Ok None
    else
      let* read = steps.read_position ~last in
      if agrees read previous then Ok read
      else (
        steps.wait_ms retry_wait_ms;
        go (left - 1) (if Option.is_some read then read else previous))
  in
  go agreeing_reads None

let far_start_px = 200.0

let log_far_start steps (w : Leg.waypoint) (p : Leg.point) ~next =
  steps.log
    (Printf.sprintf "first read %s is %.0f px from %s: %s."
       (point_text (Some p)) (distance p w.pin) w.name next)

let rec start_read_left steps (w : Leg.waypoint) ~left ~last =
  let* pos = steps.read_position ~last in
  match pos with
  | Some p when distance p w.pin > far_start_px ->
      if left = 0 then (
        log_far_start steps w p ~next:"taking no position";
        Ok None)
      else (
        log_far_start steps w p ~next:("reading again near " ^ w.name);
        start_read_left steps w ~left:(left - 1) ~last:(Some w.pin))
  | _ -> Ok pos

(* A far first read can be right (a confident whole-map read) or a misread:
   the map check reads which, and only when it fails is the minimap read
   again near the waypoint. *)
let far_start_on_map steps (w : Leg.waypoint) p =
  log_far_start steps w p ~next:"checking on the map";
  let* checked =
    map_check steps ~around:(around_both p w.pin)
      ~fallback:("reading again near " ^ w.name)
  in
  match checked with
  | Some _ -> Ok checked
  | None ->
      start_read_left steps w ~left:(implausible_reads - 1) ~last:(Some w.pin)

(* One: a far first read's map check. *)
let start_read_map_checks = 1

let start_read steps (w : Leg.waypoint) ~last =
  let* pos = steps.read_position ~last in
  match pos with
  | Some p when distance p w.pin > far_start_px -> far_start_on_map steps w p
  | _ -> Ok pos

let start_trust_px = 30.0

let off_start (start : Leg.point) read =
  Engine_run.Failure.cause "off_start"
    (Printf.sprintf
       "no two minimap reads agree within %.0f px of the plan's start %s (they \
        agree on %s): the player is not where the checkpoint starts."
       start_trust_px (point_text (Some start)) (point_text read))

(* Minimap reads that do not agree near the start (icons on the minimap, a
   standing misread) are settled by one map check: the player stands where
   the map reads, if that is near the start. *)
let start_on_map steps (start : Leg.point) read =
  steps.log
    (Printf.sprintf
       "minimap reads agree on %s, not within %.0f px of the start %s: \
        checking on the map."
       (point_text read) start_trust_px (point_text (Some start)));
  let* checked =
    map_check steps
      ~around:(start, 2. *. start_trust_px)
      ~fallback:"the start stays unconfirmed"
  in
  match checked with
  | Some p when distance p start <= start_trust_px -> Ok (Some p)
  | _ ->
      let e =
        off_start start (Option.fold ~none:read ~some:Option.some checked)
      in
      steps.log e.detail;
      Error e

let start_at ?(unread = false) steps (start : Leg.point) =
  if unread then (
    steps.log
      (Printf.sprintf
         "the start %s is where nothing reads (the plan's start_unread): taken \
          as given."
         (point_text (Some start)));
    Ok (Some start))
  else
    let* read = agreed_read steps ~last:(Some start) in
    match read with
    | Some p when distance p start <= start_trust_px -> Ok (Some p)
    | _ -> start_on_map steps start read

(* Speeds vary about 5% between holds and a camera turn ends within a few
   degrees; an unmeasured speed (the dash's) or a slope can be a third off.
   Over that the read is not where the hold went. *)
let reckon_share = 0.35
let reckon_floor_px = 25.0

let reckon_tolerance_px ~hold_px =
  Float.max reckon_floor_px (reckon_share *. hold_px)

let near_reckoned ~hold_px ~reckoned (p : Leg.point) =
  distance p reckoned <= reckon_tolerance_px ~hold_px

let log_off_reckoned steps ~hold_px ~reckoned p =
  steps.log
    (Printf.sprintf
       "read %s is %.0f px from the hold's dead-reckoned end %s (at most \
        %.0f): reading again near it."
       (point_text (Some p)) (distance p reckoned)
       (point_text (Some reckoned))
       (reckon_tolerance_px ~hold_px))

let from_reckoned reckoned =
  "going on from the dead-reckoned end " ^ point_text (Some reckoned)

let read_again_near steps ~hold_px ~reach ~reckoned =
  let* again = steps.read_position ~last:(Some reckoned) in
  match again with
  | Some p when near_reckoned ~hold_px ~reckoned p ->
      steps.log
        (Printf.sprintf "read %s agrees with the hold: going on from it."
           (point_text again));
      Ok (Some p)
  | _ ->
      steps.log
        (Printf.sprintf "read %s still disagrees: checking on the map."
           (point_text again));
      map_check steps ~around:(reckoned, reach)
        ~fallback:(from_reckoned reckoned)

(* One: [check_reckoned]'s map check. *)
let check_reckoned_map_checks = 1

(* [p] stands within {!reckon_tolerance_px} of [reckoned], or stopped short
   by {!Sidestep.stuck} (the walk steps aside). Otherwise the minimap is read
   again near [reckoned]; a read that agrees stands, else the map check reads
   the position within [reach] of [reckoned]; when it fails with the overworld
   back, the walk goes on from its estimate. Each step is logged with the
   source taken. *)
let check_reckoned steps ~reach ~from ~reckoned ~hold_px (p : Leg.point) =
  if
    near_reckoned ~hold_px ~reckoned p
    || Sidestep.stuck ~moved_px:(distance from p) ~hold_px
  then Ok (Some p)
  else (
    log_off_reckoned steps ~hold_px ~reckoned p;
    read_again_near steps ~hold_px ~reach ~reckoned)
