open Checkpoint_state
module Failure = Pokemon_engine.Failure

(* The plan's slot, else the run's fly_slot option, else the member that knows
   Fly; checked at the Fly. *)
let fly_slot t request =
  Fly_args.slot
    (Checkpoint_walks.checkpoint_fly_game_steps t)
    t.config.program_options request

let fly_request t request =
  Result.bind (fly_slot t request) (fun slot ->
      let plan = Fly_args.plan request ~slot in
      Fly.fly ~log:t.config.log plan |> lands t plan.town.landing)

let fly t (_ : Pokemon_engine.Plan.event) args =
  match Fly_args.decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok request -> fly_request t request

let lift t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Lift_ride.ride_of_args args) (fun ride ->
      Menu_input.run (fun () -> Lift_ride.ride ~log:t.config.log ride)
      |> lands t (Lift_ride.arrival ride))

let ferry t (_ : Pokemon_engine.Plan.event) args =
  Seagallop.run ~log:t.config.log ~from:(map_now t) args
  |> Result.map (fun at -> t.at <- Some at)
