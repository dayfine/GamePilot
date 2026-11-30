open Checkpoint_state
module Failure = Pokemon_engine.Failure

let flown t (request : Fly_args.request) =
  match request.user with
  | Some user -> Fly.fly ~log:t.config.log (Fly_args.plan request user)
  | None ->
      Fly.fly_any_user ~log:t.config.log ~users:t.config.field_moves
        request.town

(* The plan's slot, else the first member whose menu lists FLY, the
   recorded user first (Fly.fly_any_user). *)
let fly t (_ : Pokemon_engine.Plan.event) args =
  match Fly_args.decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok request -> lands t request.town.landing (flown t request)

let lift t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Lift_ride.ride_of_args args) (fun ride ->
      Menu_input.run (fun () -> Lift_ride.ride ~log:t.config.log ride)
      |> lands t (Lift_ride.arrival ride))

let ferry t (_ : Pokemon_engine.Plan.event) args =
  Seagallop.run ~log:t.config.log ~from:(map_now t) args
  |> Result.map (fun at -> t.at <- Some at)
