module Leg = Stick_walk.Map_leg

(* Each place the code may open the map: up to 3 checks after a hold (a
   repeated far read, a read off the dead-reckoned end, the read after a
   sidestep); per leg, its counted holds with Dead_reckoning.limit estimate
   holds after each, plus a confirm waypoint's capped holds by distance (each
   assumed to move the player, else Stall_watch fails); one per arrival, tries
   at a confirm waypoint; one for a far first read with no start; per restart,
   the battle's check, a rejoin leg and the leg again. *)

type t = { planned : int; clean : int; per_restart : int; restarts : int }

let checks_per_hold = 3
let far_start_checks = 1
let after_battle_checks = 1
let plain_arrival_checks = 1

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

let route physics ?start ~confirm waypoints =
  let legs = waypoint_checks physics ?start ~confirm waypoints in
  let start_checks = if Option.is_some start then 0 else far_start_checks in
  let rejoin = leg_checks physics ~confirm:false ~distance:0. in
  let confirms =
    List.filter (fun (w : Leg.waypoint) -> List.mem w.name confirm) waypoints
  in
  {
    planned = List.length confirms * Confirm_arrival.tries;
    clean = start_checks + List.fold_left ( + ) 0 legs;
    per_restart = after_battle_checks + rejoin + List.fold_left max 0 legs;
    restarts = Map_walk.max_resumes * List.length waypoints;
  }

let of_plan_route ~by ({ start; waypoints; _ } : Sv_rules.Walk_args.route) =
  Result.map
    (fun physics ->
      route physics
        ?start:(Option.map Plan_route.of_point start)
        ~confirm:(Plan_route.confirm_names waypoints)
        (List.map Plan_route.of_waypoint waypoints))
    (Map_walk.physics_of (Plan_route.of_travel by))

let worst t = t.clean + (t.restarts * t.per_restart)
