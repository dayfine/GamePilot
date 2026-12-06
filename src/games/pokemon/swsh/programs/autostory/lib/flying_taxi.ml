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

(* From Motostoke's middle, where the Town Map's cursor starts after 03.09:
   left onto Route 3, then a tap right snaps onto the west Pokémon Center's
   taxi point (console B, 2026-12-06). *)
let places =
  [
    ( "motostoke_west_pokemon_center",
      [ { heading = 270.; hold_ms = 250 }; { heading = 90.; hold_ms = 90 } ] );
  ]

let nudges_to place =
  match List.assoc_opt place places with
  | Some nudges -> Ok nudges
  | None ->
      Error
        (Printf.sprintf "no taxi place %s; known: %s" place
           (String.concat ", " (List.map fst places)))

let nudges_of_args obj =
  match Json_field.find "to" obj with
  | Some (`String place) -> nudges_to place
  | Some _ -> Error "to is not a string."
  | None -> Error "to is missing."
