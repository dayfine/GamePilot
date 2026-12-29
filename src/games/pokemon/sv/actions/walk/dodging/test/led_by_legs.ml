(* A made-up walk along legs, and what its way (Sv_dodging.Leg_way) answers. *)
include Led_walk
module Way = Sv_dodging.Leg_way
module Legs = Sv_rules.Route_legs
module Shown = Sv_ways.Way_shown

let leg ?(go = Legs.Ahead) ?toward ?left ?right name until : Legs.leg =
  {
    name;
    note = None;
    go;
    toward;
    keep = None;
    slope = None;
    beside = { left; right };
    until;
  }

let landmark name : Legs.landmark = { name; looks = name; read_by = name }

let route ?(landmarks = []) legs =
  match Legs.make ~legs ~landmarks:(List.map landmark landmarks) with
  | Ok route -> route
  | Error why -> OUnit2.assert_failure why

let set_off = pose 0. 0. 0.

(* What is shown gives a picture, by the walk's estimate. Hears the leg of each
   one asked for. *)
let way_of ?(asked = ignore) route ~shown =
  Way.make route ~heading:set_off.heading ~read:(fun ~leg estimate _ ->
      asked leg;
      Option.map (fun look -> look estimate) !shown)

let lead ?asked route =
  lead_from set_off (fun ~shown ~in_battle:_ ->
      Way.source (way_of ?asked route ~shown) ~camera:Source.camera_left_alone)

let opening_path route = Way.opening (way_of route ~shown:(ref None)) set_off

let opening route =
  (Sv_ways.Path_sticks.lay Sv_motion.Motion.on_foot ~before:(0., 0.)
     ~camera:As_it_is (opening_path route))
    .moves
