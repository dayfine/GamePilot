open Checkpoint_state
open Frlg_overworld
module Failure = Pokemon_engine.Failure
module C = Start_connection

let ( let* ) = Result.bind
let no_connection e = Failure.cause ~repeats:true "no_connection" e

let walks t (from : Pokemon_engine.Pose.observed) target =
  match Route_target.place_of t.world from with
  | Error _ -> false
  | Ok place ->
      Result.is_ok
        (Route_target.plan t.world ~from:place ~facing:from.faces target)

let fly_to t (town : Fly_towns.town) =
  let request : Fly_args.request = { town; slot = None } in
  Result.bind
    (Fly_args.slot
       (Checkpoint_walks.checkpoint_fly_game_steps t)
       t.config.program_options request)
    (fun slot ->
      let plan = Fly_args.plan request ~slot in
      Fly.fly ~log:t.config.log plan |> lands t town.landing)

let sail t dest =
  Seagallop.run ~log:t.config.log ~from:(map_now t) [ ("to", `String dest) ]
  |> Result.map (fun at -> t.at <- Some at)

let move_text = function
  | C.Walk_to g -> "walk to " ^ Pokemon_engine.Pose.grid_to_string g
  | Walk_outdoors -> "walk outdoors"
  | Fly town -> "Fly to " ^ town.name
  | Sail dest -> "Seagallop to " ^ dest

let make t = function
  | C.Walk_to g -> Checkpoint_walks.walk_to t g
  | Walk_outdoors -> Checkpoint_walks.walk_outdoors t
  | Fly town -> fly_to t town
  | Sail dest -> sail t dest

let too_many made target (at : Pokemon_engine.Pose.observed) =
  no_connection
    (Printf.sprintf "%d moves did not reach %s from %s" made
       (Pokemon_engine.Pose.grid_to_string target)
       (Pokemon_engine.Pose.observed_to_string at))

let next_move towns t target (at : Pokemon_engine.Pose.observed) =
  let where : C.where =
    { at; outdoors = Route_target.is_outdoors t.world at.at_map }
  in
  C.next_move towns ~walks:(walks t) where target
  |> Result.map_error no_connection

let last target = function C.Walk_to g -> g = target | _ -> false

let rec connect_from towns t target made =
  match t.at with
  | None -> Error (Failure.cause "position_unknown" "no position to start from")
  | Some at when made >= C.max_moves -> Error (too_many made target at)
  | Some at ->
      Result.bind (next_move towns t target at) (fun move ->
          t.config.log ("[Start] " ^ move_text move ^ ".");
          let* () = make t move in
          if last target move then Ok ()
          else connect_from towns t target (made + 1))

let connect t target =
  match Fly_towns.load () with
  | Error e -> Error (no_connection e)
  | Ok towns -> connect_from towns t target 0
