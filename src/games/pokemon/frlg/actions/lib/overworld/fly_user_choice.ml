module Failure = Pokemon_engine.Failure

type game_steps = {
  read_user : unit -> (Fly_user.user, Failure.cause) result;
  fly_with : Fly_user.user -> (unit, Failure.cause) result;
  close_menus : unit -> (unit, Failure.cause) result;
}

let retried_codes =
  [ "fly_unavailable"; "fly_no_takeoff"; "fly_no_landing"; "no_member_menu" ]

let read_and_fly memory steps =
  Result.bind (steps.read_user ()) (fun user ->
      Field_move_memory.remember memory Fly_user.fly user;
      steps.fly_with user)

let reread ~log memory steps (user : Fly_user.user) (cause : Failure.cause) =
  Field_move_memory.forget ~log
    ~why:(Printf.sprintf "slot %d did not fly: %s" user.slot cause.code)
    memory;
  log "Fly: reading the party again.";
  Result.bind (steps.close_menus ()) (fun () -> read_and_fly memory steps)

let remembered ~log memory steps (user : Fly_user.user) =
  log (Printf.sprintf "Fly: slot %d (remembered)." user.slot);
  match steps.fly_with user with
  | Error cause when List.mem cause.code retried_codes ->
      reread ~log memory steps user cause
  | outcome -> outcome

let fly ~log memory steps ~planned =
  match (planned, Field_move_memory.find memory Fly_user.fly) with
  | Some user, _ -> steps.fly_with user
  | None, Some user -> remembered ~log memory steps user
  | None, None -> read_and_fly memory steps
