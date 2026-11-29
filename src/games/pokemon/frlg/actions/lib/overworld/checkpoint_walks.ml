open Frlg_overworld
open Checkpoint_state
open Checkpoint_battles
module Failure = Pokemon_engine.Failure

let route_from w (at : Pokemon_engine.Pose.observed) target =
  Result.bind (Route_target.place_of w at) (fun from ->
      Route_target.plan w ~from ~facing:at.faces target
      |> Result.map (fun legs -> (from, legs)))

let walker ?(watch_trainers = false) t : Route_walk.t =
  {
    world = t.world;
    gait = t.config.gait;
    flee = t.config.flee;
    fight_trainer =
      (fun () ->
        Trainer_battles.play ~log:t.config.log ~fight:(battle t) ~battles:1);
    watch_trainers;
    log = t.config.log;
  }

let arrived t (ended : Route_walk.at) =
  t.at <- Some (Route_target.observed_of t.world ended.place ended.facing)

let walk_from ?watch_trainers t (at : Pokemon_engine.Pose.observed) target =
  match route_from t.world at target with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok (place, legs) ->
      Result.map (arrived t)
        (Route_walk.walk (walker ?watch_trainers t)
           { place; facing = at.faces }
           legs)

let no_position = Failure.cause "position_unknown" "no position to walk from"

let walk_to ?watch_trainers t (target : Pokemon_engine.Pose.grid) =
  match t.at with
  | None -> Error no_position
  | Some at -> walk_from ?watch_trainers t at target

(* The plan's [step] (Route_walk.step). *)
let step_from t (at : Pokemon_engine.Pose.observed) direction =
  match Route_target.place_of t.world at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok place ->
      Route_walk.step (walker t) { place; facing = at.faces } direction

let step t event direction =
  Result.bind (Option.to_result ~none:no_position t.at) (fun at ->
      step_from t at direction)
  |> Result.map (arrived t)
  |> declared t event
