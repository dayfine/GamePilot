module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind
let point_text = Walk_reads.point_text

type verdict =
  | Confirmed of Leg.point option
  | Elsewhere of Leg.point
  | Unconfirmed

let radius (physics : Stick_walk.Move_physics.t) (w : Leg.waypoint) =
  Float.max physics.arrive_within w.stop_radius

let log_elsewhere (steps : Walk_reads.game_steps) (w : Leg.waypoint) estimate
    (p : Leg.point) =
  steps.log
    (Printf.sprintf
       "the estimate %s at %s is not where the player is: the reads put it at \
        %s, %.0f px from the pin; walking on."
       (point_text estimate) w.name (point_text (Some p))
       (Walk_reads.distance p w.pin))

let log_unconfirmed (steps : Walk_reads.game_steps) (w : Leg.waypoint) estimate
    =
  steps.log
    (Printf.sprintf "arrived at %s on the estimate %s; no read confirms it."
       w.name (point_text estimate))

(* Two reads off the estimate by more than this open the map check: the
   minimap can misread the same far spot again and again (dusk, sand). *)
let check_on_map_px = 25.0

let log_check_on_map (steps : Walk_reads.game_steps) estimate (p : Leg.point) =
  steps.log
    (Printf.sprintf
       "two reads put the player at %s, %.0f px from the estimate %s: checking \
        on the map."
       (point_text (Some p))
       (Walk_reads.distance p estimate)
       (point_text (Some estimate)))

let near_pin physics (w : Leg.waypoint) p =
  Walk_reads.distance p w.pin <= radius physics w

(* Where two agreeing reads off the estimate put the player: a far pair
   stands only when the map check reads it; when the map does not read, the
   estimate stays an estimate. *)
let checked_read steps ~estimate (p : Leg.point) =
  match estimate with
  | Some e when Walk_reads.distance p e > check_on_map_px ->
      log_check_on_map steps e p;
      Walk_reads.map_check_between steps e p
        ~fallback:"the two reads are not taken"
  | _ -> Ok (Some p)

let log_unread (steps : Walk_reads.game_steps) (w : Leg.waypoint) e =
  steps.log
    (Printf.sprintf
       "no two reads confirm the estimate %s at %s: checking on the map."
       (point_text (Some e)) w.name)

(* No two reads agree at the arrival: the minimap's centre can be covered
   (a quest marker), so the map check reads between the estimate
   and the pin; when the map does not read, the estimate stays an estimate. *)
let unread_on_map steps (w : Leg.waypoint) = function
  | Some e ->
      log_unread steps w e;
      Walk_reads.map_check_between steps e w.pin
        ~fallback:"the estimate stays an estimate"
  | None -> Ok None

let verdict steps physics (w : Leg.waypoint) estimate = function
  | Some p when near_pin physics w p ->
      steps.Walk_reads.log
        (Printf.sprintf "arrived at %s %s, the estimate %s confirmed." w.name
           (point_text (Some p)) (point_text estimate));
      Confirmed (Some p)
  | Some p ->
      log_elsewhere steps w estimate p;
      Elsewhere p
  | None ->
      log_unconfirmed steps w estimate;
      Unconfirmed

let check_estimate (steps : Walk_reads.game_steps) physics (w : Leg.waypoint)
    estimate =
  let* read = Walk_reads.agreed_read steps ~last:estimate in
  let* read =
    match read with
    | Some p when not (near_pin physics w p) -> checked_read steps ~estimate p
    | Some _ -> Ok read
    | None -> unread_on_map steps w estimate
  in
  Ok (verdict steps physics w estimate read)

(* One: [checked_read]'s or [unread_on_map]'s, never both. *)
let check_map_checks = 1

let check (steps : Walk_reads.game_steps) physics (w : Leg.waypoint) pos
    ~reckoned =
  if reckoned = 0 then (
    steps.log (Printf.sprintf "arrived at %s %s." w.name (point_text pos));
    Ok (Confirmed pos))
  else check_estimate steps physics w pos

let unconfirmed ~name (w : Leg.waypoint) estimate =
  Engine_run.Failure.cause "arrival_not_confirmed"
    (Printf.sprintf
       "SV %s: the walk ended at %s on an estimate %s that no two reads \
        confirmed."
       name w.name (point_text estimate))

let at_walk_end ~name waypoints (pos, stopped, reckoned) =
  match List.rev waypoints with
  | last :: _ when reckoned > 0 && not stopped ->
      Error (unconfirmed ~name last (Option.join pos))
  | _ -> Ok ()
