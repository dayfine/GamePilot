open Grid_maps
open Grid_geometry

type leg = Connected_maps.place Grid_planning.Leg.t

let replan_to world place facing (goal : leg) =
  Grid_planning.Leg_planner.plan (Frlg_steps.model world) ~start:place
    ~start_facing:(Some facing)
    ~at_goal:(fun p -> Connected_maps.compare_place p goal.finish = 0)
    ~goal_facing:(Some goal.facing_after)

let rec last = function [] -> None | [ x ] -> Some x | _ :: rest -> last rest

let replan world place facing legs =
  Option.bind (last legs) (replan_to world place facing)

let blocked_failure (leg : leg) why =
  let detail =
    Printf.sprintf "%s: a message at every hold; %s"
      (Direction.name leg.direction)
      why
  in
  Error (Pokemon_engine.Failure.cause "leg_blocked" detail)

let rejoin ~log world ~before (leg : leg) legs =
  let starts = Before_signs.possible_starts ~before leg in
  match Before_signs.stops world starts leg with
  | [ stop ] -> (
      log
        (Printf.sprintf "Route: a sign ahead speaks at every hold; on from %s."
           (Tile_pos.to_string stop.tile));
      match replan world stop leg.direction legs with
      | Some legs -> Ok (stop, legs)
      | None -> blocked_failure leg "no walk on from the sign")
  | [] -> blocked_failure leg "no sign on the maps is ahead: off the route"
  | _ -> blocked_failure leg "more than one sign could be ahead"

(* Rejoin the interrupted leg's end first so remaining authored legs stay intact. *)
let plan_past_trainer world place facing = function
  | [] -> Some []
  | leg :: rest -> (
      match replan_to world place facing leg with
      | Some to_end -> Some (to_end @ rest)
      | None -> replan world place facing (leg :: rest))

let past_trainer world (place : Connected_maps.place) ~facing legs =
  match plan_past_trainer world place facing legs with
  | Some legs -> Ok legs
  | None ->
      let detail =
        Printf.sprintf "no walk on from %s past where the trainer may stand"
          (Tile_pos.to_string place.tile)
      in
      Error (Pokemon_engine.Failure.cause "trainer_in_the_way" detail)
