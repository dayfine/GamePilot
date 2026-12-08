module Failure = Engine_run.Failure

type game_steps = {
  walk : Swsh_rules.walk -> (unit, Failure.cause) result;
  mash_until_overworld : int -> (unit, Failure.cause) result;
}

let action_name = "gym_leader_battle"
let default_walk_ms = 6000
let ( let* ) = Result.bind

let walk_in walk_ms : Swsh_rules.walk =
  {
    legs = [ { angle_deg = 0.0; walk_ms } ];
    camera_x = [];
    style = Steer;
    endpoint = None;
    stop_on_wall = false;
    stop_on_area = false;
    stall_check = false;
    wait_before_ms = 0;
    earliest_end_ms = 0;
    area = None;
  }

let run steps ~walk_ms ~timeout_ms =
  let* () = steps.walk (walk_in walk_ms) in
  steps.mash_until_overworld timeout_ms

let where = action_name ^ " args: "

let positive name = function
  | n when n > 0 -> Ok n
  | _ -> Error (where ^ name ^ " must be positive.")

let walk_ms args =
  match Json_field.find "walk_ms" args with
  | None -> Ok default_walk_ms
  | Some _ ->
      Result.bind (Json_field.int ~where "walk_ms" args) (positive "walk_ms")

let parse args =
  let* walk_ms = walk_ms args in
  let* timeout_ms =
    Result.bind
      (Json_field.int ~where "timeout_ms" args)
      (positive "timeout_ms")
  in
  Ok (walk_ms, timeout_ms)

let action steps _ args =
  match parse args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok (walk_ms, timeout_ms) -> run steps ~walk_ms ~timeout_ms
