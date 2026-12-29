module Failure = Engine_run.Failure
module Estimate = Sv_place.Walk_estimate
module Route = Sv_rules.Goal_route

let ( let* ) = Result.bind
let failed code text = Error (Failure.cause code text)

(* Seconds of running. A scene starts within a few of its place, and the count
   to it is off by a few more when the last pictures told none. *)
let near_the_end = 10.

let check_end (route : Route.t) estimate ~log =
  let at = Estimate.at estimate ~t_ms:(Effects.now ()) in
  let off = Route.distance { x = at.x; y = at.y } route.goal in
  let text =
    Printf.sprintf
      "ended at right %.1f ahead %.1f, %.1f s from the route's last place." at.x
      at.y off
  in
  log ("way: " ^ text);
  if off > near_the_end then failed "talk_off_route" ("The walk " ^ text)
  else Ok ()

let walk ~delays ~picture ~legs reader (route : Route.t) ~log play =
  let motion = Sv_motion.Motion.on_foot in
  let estimate =
    ref (Estimate.start delays motion ~tilt:Estimate.lowered_tilt route.from)
  in
  let read = Place_reader.newest_place reader in
  let way =
    Sv_dodging.Place_way.make route ~read ~read_in_battle:(fun () ->
        Place_reader.look_in_battle reader !estimate)
  in
  let source =
    Sv_dodging.Place_way.source way
      ~camera:
        (Camera_leveller.camera
           (Camera_leveller.make ~picture ~when_lost:Level))
  in
  let* () =
    Leg_log.following legs route.described estimate @@ fun () ->
    Place_reader.leading reader estimate (fun () ->
        play source ~estimate
          (Sv_dodging.Way_source.Path (Sv_dodging.Place_way.opening way motion)))
  in
  check_end route !estimate ~log

let not_read ~route =
  failed "no_route"
    (Printf.sprintf "the route %S was not read before the run." route)

let with_way ~delays ~picture ~reader ~legs ~routes ~log ~route:name play =
  match (reader, List.assoc_opt name routes) with
  | None, _ ->
      failed "no_place_maps" "no maps to read the walk's places in are held."
  | _, None -> not_read ~route:name
  | Some reader, Some route ->
      walk ~delays ~picture ~legs reader route ~log play
