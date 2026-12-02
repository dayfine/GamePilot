module Leg = Stick_walk.Timed_legs
module Last_leg = Stick_walk.Last_leg
module Failure = Engine_run.Failure

type observation =
  | Overworld
  | Endpoint of Engine_rules.Stick_endpoint.t
  | Battle
  | Unknown

type screen = { at_ms : float; observation : observation }

type game_steps = {
  submit : Wire.command -> unit;
  confirm_control : unit -> (unit, Failure.cause) result;
  read_screen : unit -> screen;
}

let ( let* ) = Result.bind
let battle = Failure.cause "battle_on_screen" "battle interrupted the walk"

let unknown =
  Failure.cause "walk_unknown_screen" "unrecognised screen during walk"

let early_end =
  Failure.cause "walk_early_end" "screen event before the last leg"

let hold_before_last steps ~degrees duration_ms =
  let* () = Leg.hold steps.submit ~degrees duration_ms in
  match (steps.read_screen ()).observation with
  | Battle -> Error battle
  | Unknown -> Error unknown
  | Endpoint _ -> Error early_end
  | Overworld -> Ok ()

let wrong_endpoint endpoint =
  Failure.cause "walk_wrong_end"
    ("unexpected walk endpoint: " ^ Engine_rules.Stick_endpoint.name endpoint)

let check expected earliest_end_ms screen ~held_ms =
  match screen.observation with
  | Battle -> Some (Error battle)
  | Unknown -> Some (Error unknown)
  | Endpoint endpoint when endpoint <> expected ->
      Some (Error (wrong_endpoint endpoint))
  | Endpoint _ when held_ms >= earliest_end_ms -> Some (Ok ())
  | Overworld | Endpoint _ -> None

let timed_out endpoint duration_ms =
  Failure.cause "walk_no_end"
    (Printf.sprintf "%s did not show within %d ms of the last leg"
       (Engine_rules.Stick_endpoint.name endpoint)
       duration_ms)

let run_last steps endpoint earliest_end_ms (leg : Engine_rules.Stick_leg.t) =
  let game_steps =
    Last_leg.
      {
        hold_direction = Leg.hold steps.submit ~degrees:leg.angle_deg;
        read_screen = steps.read_screen;
        read_at_ms = (fun screen -> screen.at_ms);
      }
  in
  match
    Last_leg.play game_steps ~budget:Command_time ~duration_ms:leg.walk_ms
      ~check:(check endpoint earliest_end_ms)
  with
  | Error cause -> Error cause
  | Ok (Ended outcome) -> outcome
  | Ok (Spent _) -> Error (timed_out endpoint leg.walk_ms)

let walk_legs steps (walk : Swsh_rules.walk) last preceding =
  if walk.wait_before_ms > 0 then
    steps.submit (Wire.Wait { wait_ms = walk.wait_before_ms });
  let* () = steps.confirm_control () in
  let game_steps =
    Leg.
      { before_leg = (fun _ _ -> ()); hold_direction = hold_before_last steps }
  in
  match walk.endpoint with
  | None -> Leg.play game_steps walk.legs
  | Some endpoint ->
      let* () = Leg.play game_steps (List.rev preceding) in
      run_last steps endpoint walk.earliest_end_ms last

let run steps (walk : Swsh_rules.walk) =
  match List.rev walk.legs with
  | [] -> Error (Failure.cause ~repeats:true "walk_no_legs" "walk needs a leg")
  | last :: preceding -> walk_legs steps walk last preceding
