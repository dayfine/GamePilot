(* A made-up walk along places, and what its way (Sv_dodging.Place_way) answers. *)
open OUnit2
open Matchers
module Way = Sv_dodging.Place_way
module Source = Sv_dodging.Way_source
module Sent = Sv_motion.Sent_sticks
module Estimate = Sv_place.Walk_estimate
module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

let pose x y heading : Sv_motion.Goal_walk.pose = { x; y; heading }
let place x y : Route.point = { x; y }
let ahead = Made_up_walk.ahead

let batch ?(from_ms = 0.) moves : Sent.batch =
  { asked_ms = from_ms; from_ms; moves }

(* {1 Made-up walks: 30 s straight ahead from (0, 0)} *)

let route : Route.t =
  {
    read_by = Maps { set = "made up" };
    from = pose 0. 0. 0.;
    via = [];
    goal = place 0. 30.;
    floor = Lawn;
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

let running = [ batch [ ahead 30_000 ] ]

(* A way, the walk's estimate and what it was told. *)
type led = {
  mutable source : Source.t;
  estimate : Estimate.t ref;
  shown : Sv_place.Place_belief.picture option ref;
  in_battle : Sv_motion.Goal_walk.pose option ref;  (** what its camera shows *)
  mutable told : Sent.batch list;
}

let lead (route : Route.t) =
  let estimate =
    ref
      (Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
         ~tilt:Estimate.lowered_tilt route.from)
  in
  let shown = ref None in
  let in_battle = ref None in
  let way =
    Way.make route
      ~read:(fun _ -> !shown)
      ~read_in_battle:(fun () -> !in_battle)
  in
  let source = Way.source way ~camera:Source.camera_left_alone in
  { source; estimate; shown; in_battle; told = [] }

let picture t_ms : Source.event = Picture { seq = 0; t_ms; probes = [] }

(* What it says to this once these batches have been sent. *)
let path_on ?(batches = running) t event =
  let tell batch =
    if not (List.mem batch t.told) then (
      t.told <- batch :: t.told;
      t.estimate := Estimate.sent !(t.estimate) batch)
  in
  List.iter tell batches;
  let told = t.source.on !(t.estimate) event in
  t.source <- told.next;
  t.estimate := told.estimate;
  told.answer

type way = { moves : Args.stick_move list; worked_out : Source.worked_out }

(* The path's sticks, as if they were laid at its own start. *)
let laid t (run : Source.run) =
  let worked_out = run.worked_out in
  match run.stretch with
  | Moves moves -> { moves; worked_out }
  | Path path ->
      let sent = Estimate.sticks !(t.estimate) in
      let before = Sent.left_until sent worked_out.start_ms in
      let on_foot = Sv_motion.Motion.on_foot in
      let { Sv_ways.Path_sticks.moves; _ } =
        Sv_ways.Path_sticks.lay on_foot ~before ~camera:As_it_is path
      in
      { moves; worked_out }

let ask ?batches t t_ms = path_on ?batches t (picture t_ms)

(* A picture 0.3 s old shows the player at (x, y). *)
let read t ~at_ms ?(heading = 0.) x y =
  t.shown :=
    Some { taken_ms = at_ms -. 300.; read_ms = at_ms; place = pose x y heading }

let way t =
  matching ~msg:"no way" (function
    | Source.Run run -> Some (laid t run)
    | Nothing_new | Unknown _ | Give_up _ | At_the_end -> None)

let path =
  matching ~msg:"no path" (function
    | Source.Run { stretch = Path path; _ } -> Some path
    | _ -> None)

let points = field (fun (path : Sv_ways.Planned_path.t) -> path.points)
let nothing_new answer = assert_that answer (equal_to Source.Nothing_new)

let unknown =
  matching ~msg:"not unknown" (function
    | Source.Unknown why -> Some why
    | Run _ | Nothing_new | Give_up _ | At_the_end -> None)

let gives_up =
  matching ~msg:"goes on" (function
    | Source.Give_up why -> Some why
    | Run _ | Nothing_new | Unknown _ | At_the_end -> None)

let is_at_the_end answer = assert_that answer (equal_to Source.At_the_end)

let opening_path route =
  Way.opening
    (Way.make route ~read:(fun _ -> None) ~read_in_battle:(fun () -> None))
    Sv_motion.Motion.on_foot

let opening route =
  (Sv_ways.Path_sticks.lay Sv_motion.Motion.on_foot ~before:(0., 0.)
     ~camera:As_it_is (opening_path route))
    .moves
