(* A made-up walk along places, and what its way (Sv_dodging.Place_way) answers. *)
open OUnit2
include Led_walk
module Way = Sv_dodging.Place_way
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }

(* {1 Made-up walks: 30 s straight ahead from (0, 0)} *)

let route : Route.t =
  {
    read_by = Maps { set = "made up" };
    from = pose 0. 0. 0.;
    via = [];
    goal = place 0. 30.;
    hazards = [];
    level_ground = Nowhere;
    unplaced_ms = 6_000.;
    described = { legs = []; landmarks = []; sights = [] };
  }

(* The last place is the goal. *)
let through places (route : Route.t) =
  match List.rev places with
  | goal :: before -> { route with via = List.rev before; goal }
  | [] -> assert_failure "a route has a goal"

let lead (route : Route.t) =
  lead_from route.from (fun ~shown ~in_battle ->
      Way.source
        (Way.make route
           ~read:(fun _ -> !shown)
           ~read_in_battle:(fun () -> !in_battle))
        ~camera:Source.camera_left_alone)

(* A picture 0.3 s old shows the player at (x, y). *)
let read t ~at_ms ?(heading = 0.) x y =
  t.shown :=
    Some
      ({ taken_ms = at_ms -. 300.; read_ms = at_ms; place = pose x y heading }
        : Sv_place.Place_belief.picture)

let opening_path route =
  Way.opening
    (Way.make route ~read:(fun _ -> None) ~read_in_battle:(fun () -> None))
    Sv_motion.Motion.on_foot

let opening route =
  (Sv_ways.Path_sticks.lay Sv_motion.Motion.on_foot ~before:(0., 0.)
     ~camera:As_it_is (opening_path route))
    .moves
