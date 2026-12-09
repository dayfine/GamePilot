(* One FireRed plan route walked on the overworld sim
   (Frlg_overworld_fixtures.Overworld_sim), with or without faults: planned as
   the runner plans it (Route_target), or a plan's legs as written (Fixed_legs),
   from a pose, then walked as the runner
   walks it (Route_walk, running). Planning is the slow part: a sweep plans a
   route once and walks it under every fault. *)

open Grid_geometry
open Frlg_overworld
module Sim = Frlg_overworld_fixtures.Overworld_sim
module Pose = Pokemon_engine.Pose
module Failure = Pokemon_engine.Failure

(* What came of a route event. *)
type outcome =
  | Walked of Pose.observed  (** On the target, where the walker reckons. *)
  | Failed of string
  | Not_walked of string  (** Why the sim does not walk it yet. *)

(* A route planned from a pose: what each walk of it starts from. *)
type planned = {
  world : Frlg_steps.world;
  place : Grid_maps.Connected_maps.place;
  faces : Direction.t option;
  legs : Grid_maps.Connected_maps.place Grid_planning.Leg.t list;
  target : Pose.grid;
}

let plan world (route : Pokemon_engine.Pokemon_action.route)
    (from : Pose.observed) =
  let world =
    Frlg_steps.with_avoid_holes world ~avoid_holes:route.avoid_holes
  in
  match Route_target.place_of world from with
  | Error e -> Error e
  | Ok place -> (
      match
        Route_target.plan world ~from:place ~facing:from.faces route.target
      with
      | Error e -> Error ("no walk planned: " ^ e)
      | Ok legs ->
          Ok { world; place; faces = from.faces; legs; target = route.target })

(* A plan's [legs] (Fixed_legs) from a pose, ending where the legs do; else
   why it is not walked, or failed when the legs go nowhere. *)
let plan_legs world legs (from : Pose.observed) =
  match Route_target.place_of world from with
  | Error e -> Error (Not_walked e)
  | Ok place -> (
      match Fixed_legs.plan world ~from:place legs with
      | Error e -> Error (Failed ("bad legs: " ^ e))
      | Ok [] -> Error (Failed "no legs")
      | Ok walk ->
          let last = List.nth walk (List.length walk - 1) in
          let finish = Route_target.observed_of world last.finish None in
          let target : Pose.grid =
            { map = finish.at_map; tiles = [ finish.at_tile ]; facing = None }
          in
          Ok { world; place; faces = from.faces; legs = walk; target })

let walker sim world : Route_walk.t =
  {
    world;
    gait = Running;
    flee = Sim.flee sim;
    fight_trainer =
      (fun () ->
        Error (Failure.cause "trainer_battle" "no trainer battles on the sim"));
    watch_trainers = false;
    walked = Walked_trail.create ();
    log = ignore;
  }

let pose_text (at : Pose.observed) = Pose.observed_to_string at

(* The walk's end: the sim's player on the target, where the walker reckons,
   with nothing on the way the game would not have let pass. *)
let ended (sim : Sim.t) (target : Pose.grid) (at : Route_walk.at) =
  let truth = Route_target.observed_of sim.world sim.place (Some sim.facing) in
  let reckoned = Route_target.observed_of sim.world at.place at.facing in
  if at.place <> sim.place then
    Failed
      (Printf.sprintf "on %s, reckoned on %s" (pose_text truth)
         (pose_text reckoned))
  else if not (Pose.grid_matches target truth) then
    Failed (Printf.sprintf "on %s, not the target" (pose_text truth))
  else
    match sim.violations with
    | [] -> Walked reckoned
    | last :: _ -> Failed ("a violation on the way: " ^ last)

(* The walk's outcome, and the sim it ran on. *)
let walk ?faults (p : planned) =
  let facing = Option.value p.faces ~default:South in
  let sim = Sim.create ?faults p.world p.place facing in
  let at : Route_walk.at = { place = p.place; facing = p.faces } in
  let outcome =
    match
      Sim.run sim (fun () -> Route_walk.walk (walker sim p.world) at p.legs)
    with
    | Ok at -> ended sim p.target at
    | Error cause -> Failed (Failure.cause_to_string cause)
    | exception e -> Failed (Printexc.to_string e)
  in
  (outcome, sim)

let outcome_text = function
  | Walked at -> "ok, on " ^ pose_text at
  | Failed why -> "FAILED: " ^ why
  | Not_walked why -> "not walked: " ^ why
