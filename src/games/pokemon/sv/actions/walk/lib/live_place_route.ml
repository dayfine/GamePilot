module Failure = Engine_run.Failure

let ( let* ) = Result.bind
let failed code text = Error (Failure.cause code text)

(* Seconds of running. A scene starts within a few of its place, and the count
   to it is off by a few more when the last pictures told none. *)
let near_the_end = 10.

let from_the_end (route : Place_way.route) (at : Sv_nav.Goal_walk.pose) =
  List.fold_left
    (fun _ (p : Sv_rules.Goal_route.point) ->
      Float.hypot (p.x -. at.x) (p.y -. at.y))
    0. route.places

let check_end route way ~log =
  let at = Place_way.player way ~t_ms:(Effects.now ()) in
  let off = from_the_end route at in
  let text =
    Printf.sprintf
      "ended at right %.1f ahead %.1f, %.1f s from the route's last place." at.x
      at.y off
  in
  log ("way: " ^ text);
  if off > near_the_end then failed "talk_off_route" ("The walk " ^ text)
  else Ok ()

let walk ~picture place_log route ~log play =
  let way = Place_way.make route in
  let opening = Place_way.opening route in
  let level = Level_while_running.make ~picture ~opening in
  let* () =
    Live_place_log.leading place_log way level (fun () ->
        play (Level_while_running.source level (Place_way.source way)) opening)
  in
  check_end route way ~log

let with_way ~picture ~place_log ~routes ~log ~route:name play =
  match (place_log, List.assoc_opt name routes) with
  | None, _ ->
      failed "no_place_maps" "no maps to read the walk's places in are held."
  | _, None ->
      failed "no_route"
        (Printf.sprintf "the route %S was not read before the run." name)
  | Some place_log, Some route -> walk ~picture place_log route ~log play
