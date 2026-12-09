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
       "the estimate %s at %s is not where the player is: two reads put it at \
        %s, %.0f px from the pin; walking on."
       (point_text estimate) w.name (point_text (Some p))
       (Walk_reads.distance p w.pin))

let check_estimate (steps : Walk_reads.game_steps) physics (w : Leg.waypoint)
    estimate =
  let* read = Walk_reads.agreed_read steps ~last:estimate in
  match read with
  | Some p when Walk_reads.distance p w.pin <= radius physics w ->
      steps.log
        (Printf.sprintf "arrived at %s %s, the estimate %s confirmed." w.name
           (point_text read) (point_text estimate));
      Ok (Confirmed read)
  | Some p ->
      log_elsewhere steps w estimate p;
      Ok (Elsewhere p)
  | None ->
      steps.log
        (Printf.sprintf "arrived at %s on the estimate %s; no read confirms it."
           w.name (point_text estimate));
      Ok Unconfirmed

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
