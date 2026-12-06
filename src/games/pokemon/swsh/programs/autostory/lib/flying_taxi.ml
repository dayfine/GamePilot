module Failure = Engine_run.Failure

type game_steps = {
  open_menu : unit -> (unit, Failure.cause) result;
  press : Wire.button -> int -> unit;
  nudge : float -> int -> (unit, Failure.cause) result;
  wait_for_landing : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

type nudge = { heading : float; hold_ms : int }

let ( let* ) = Result.bind
let nav_ms = 500
let map_open_ms = 2_500
let prompt_ms = 1_500

let rec nudge_all steps = function
  | [] -> Ok ()
  | n :: rest ->
      let* () = steps.nudge n.heading n.hold_ms in
      nudge_all steps rest

let run steps nudges =
  let* () = steps.open_menu () in
  steps.press Wire.Down nav_ms;
  steps.press Wire.A map_open_ms;
  let* () = nudge_all steps nudges in
  steps.press Wire.A prompt_ms;
  steps.press Wire.A prompt_ms;
  steps.log "SwSh taxi: called a Flying Taxi from the Town Map.";
  steps.wait_for_landing ()

let number = function
  | `Int d -> Ok (float_of_int d)
  | `Float d -> Ok d
  | _ -> Error "cursor holds a non-number."

let nudge_of_json = function
  | `List [ heading; `Int hold_ms ] when hold_ms > 0 ->
      Result.map (fun heading -> { heading; hold_ms }) (number heading)
  | _ -> Error "cursor holds something other than [heading, hold_ms > 0]."

let nudges_of_args obj =
  match Json_field.find "cursor" obj with
  | Some (`List items) -> Json_field.map_list nudge_of_json items
  | Some _ -> Error "cursor is not a list."
  | None -> Error "cursor is missing."
