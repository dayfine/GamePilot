open Checkpoint_state
module Failure = Pokemon_engine.Failure

(* The plan's slot, else the first member that knows Fly, read. *)
let fly_user t (request : Fly_args.request) =
  match request.user with
  | Some user -> Ok user
  | None -> Fly_user.read ~log:t.config.log

let fly t (_ : Pokemon_engine.Plan.event) args =
  match Fly_args.decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok request ->
      Result.bind (fly_user t request) (fun user ->
          let plan = Fly_args.plan request user in
          Fly.fly ~log:t.config.log plan |> lands t plan.town.landing)

let lift t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Lift_ride.ride_of_args args) (fun ride ->
      Menu_input.run (fun () -> Lift_ride.ride ~log:t.config.log ride)
      |> lands t (Lift_ride.arrival ride))

let ferry t (_ : Pokemon_engine.Plan.event) args =
  Seagallop.run ~log:t.config.log ~from:(map_now t) args
  |> Result.map (fun at -> t.at <- Some at)
