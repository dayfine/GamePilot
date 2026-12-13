module Leg = Stick_walk.Map_leg

(* Counts every place the walk may open the map, from the route alone: per
   hold, leg, arrival, start and restart. *)

type t = { planned : int; clean : int; per_restart : int; restarts : int }

let checks_per_hold =
  Dead_reckoning.read_or_reckon_map_checks + Walk_reads.read_near_map_checks

let far_start_checks = Walk_reads.start_read_map_checks
let after_battle_checks = Dead_reckoning.after_battle_map_checks
let plain_arrival_checks = Arrival_check.check_map_checks

let arrival_checks ~confirm =
  if confirm then Confirm_arrival.tries else plain_arrival_checks

(* A counted hold, then up to [Dead_reckoning.limit] capped ones from an
   estimate. *)
let counted_holds (physics : Stick_walk.Move_physics.t) =
  (physics.corrections + 1) * (1 + Dead_reckoning.limit)

let confirm_holds physics ~distance =
  let px = Dead_reckoning.hold_px physics ~hold_ms:Confirm_arrival.hold_ms in
  int_of_float (Float.ceil (distance /. px))

let leg_checks physics ~confirm ~distance =
  let holds =
    counted_holds physics
    + if confirm then confirm_holds physics ~distance else 0
  in
  (holds * checks_per_hold) + arrival_checks ~confirm

(* Each waypoint's leg checks, its distance from the one before (or the
   start). *)
let waypoint_checks physics ?start ~confirm waypoints =
  let go (from, acc) (w : Leg.waypoint) =
    let distance =
      Option.fold ~none:0. ~some:(fun f -> Walk_reads.distance f w.pin) from
    in
    let checks =
      leg_checks physics ~confirm:(List.mem w.name confirm) ~distance
    in
    (Some w.pin, checks :: acc)
  in
  snd (List.fold_left go (start, []) waypoints)

(* An aim point's confirm is one map check of where its hold got to
   ({!Steered_route}), not a confirm arrival's tries. *)
let planned_checks ~aim (w : Leg.waypoint) =
  if List.mem w.name aim then 1 else Confirm_arrival.tries

let route physics ?start ?(aim = []) ~confirm waypoints =
  let legs = waypoint_checks physics ?start ~confirm waypoints in
  let start_checks = if Option.is_some start then 0 else far_start_checks in
  let rejoin = leg_checks physics ~confirm:false ~distance:0. in
  let confirms =
    List.filter (fun (w : Leg.waypoint) -> List.mem w.name confirm) waypoints
  in
  {
    planned = List.fold_left (fun n w -> n + planned_checks ~aim w) 0 confirms;
    clean = start_checks + List.fold_left ( + ) 0 legs;
    per_restart = after_battle_checks + rejoin + List.fold_left max 0 legs;
    restarts = Map_walk.max_resumes * List.length waypoints;
  }

let of_plan_route ~by ({ start; waypoints; _ } : Sv_rules.Walk_args.route) =
  Result.map
    (fun physics ->
      route physics
        ?start:(Option.map Plan_route.of_point start)
        ~aim:(Plan_route.aim_names waypoints)
        ~confirm:(Plan_route.confirm_names waypoints)
        (List.map Plan_route.of_waypoint waypoints))
    (Map_walk.physics_of (Plan_route.of_travel by))

let worst t = t.clean + (t.restarts * t.per_restart)
