open Checkpoint_state
module Failure = Pokemon_engine.Failure

let fly_with t request user =
  let plan = Fly_args.plan request user in
  Fly.fly ~log:t.config.log plan |> lands t plan.town.landing

let close_menus ~log () =
  Menu_input.run (fun () -> Menu_input.close_to_overworld ~label:"fly" ~log)

let fly_steps t (request : Fly_args.request) : Fly_user_choice.game_steps =
  let log = t.config.log in
  {
    read_user = (fun () -> Fly_user.read ~log);
    fly_with = fly_with t request;
    close_menus = close_menus ~log;
  }

(* The plan's slot, else the member remembered, else the first member that
   knows Fly, read and remembered (Fly_user_choice). *)
let fly t (_ : Pokemon_engine.Plan.event) args =
  match Fly_args.decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok request ->
      Fly_user_choice.fly ~log:t.config.log t.config.field_move_users
        (fly_steps t request) ~planned:request.user

let lift t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Lift_ride.ride_of_args args) (fun ride ->
      Menu_input.run (fun () -> Lift_ride.ride ~log:t.config.log ride)
      |> lands t (Lift_ride.arrival ride))

let ferry t (_ : Pokemon_engine.Plan.event) args =
  Seagallop.run ~log:t.config.log ~from:(map_now t) args
  |> Result.map (fun at -> t.at <- Some at)
