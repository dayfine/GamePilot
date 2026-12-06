module Input = Switch.Menu_input
module Failure = Engine_run.Failure

type screen = {
  question_ready : bool;
  yes_selected : bool;
  dialog : bool;
  main_menu : bool;
  objective_shown : bool;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  close_menu : unit -> (unit, Failure.cause) result;
}

let ( let* ) = Result.bind
let release_ms = 450
let prompt_timeout_ms = 4_000
let scene_timeout_ms = 85_000
let quiet_ticks_before_menu_probe = 2

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let require inp check code message =
  if Input.wait_for inp ~timeout_ms:prompt_timeout_ms check then Ok ()
  else Error (Failure.cause code message)

let interact inp =
  Input.press inp Wire.A release_ms;
  require inp
    (fun s -> s.question_ready)
    "expected_question_missing" "Interacting did not open the expected question"

let turn steps (leg : Engine_rules.Stick_leg.t) =
  match
    Switch.Stick_tilt.tilt ~degrees:leg.angle_deg ~duration_ms:leg.walk_ms
      ~release_ms ()
  with
  | Ok command ->
      steps.submit [ command ];
      Ok ()
  | Error reason -> Error (Failure.cause "dialogue_turn_failed" reason)

let open_question steps inp ~retry_turn =
  match (interact inp, retry_turn) with
  | Error _, Some leg when not (steps.read_screen ()).dialog ->
      let* () = turn steps leg in
      interact inp
  | result, _ -> result

let require_yes inp =
  require inp
    (fun s -> s.yes_selected)
    "expected_yes_missing" "Yes was not selected on the expected question"

let talk_to_choice steps ~retry_turn =
  let inp = input steps in
  let* () = open_question steps inp ~retry_turn in
  if not (steps.read_screen ()).yes_selected then
    Input.press inp Wire.A release_ms;
  require_yes inp

let answer_yes steps =
  let inp = input steps in
  let* () = require_yes inp in
  Input.press inp Wire.A release_ms;
  Ok ()

let check_objective steps screen =
  if screen.objective_shown then steps.close_menu ()
  else
    Error
      (Failure.cause "expected_objective_missing"
         "The X menu did not show the expected objective")

let scene steps =
  let inp = input steps in
  let deadline = steps.now () +. float_of_int scene_timeout_ms in
  let rec loop quiet =
    let screen = steps.read_screen () in
    if screen.main_menu then check_objective steps screen
    else if steps.now () >= deadline then
      Error (Failure.cause "scene_timeout" "The scene did not end")
    else if quiet >= quiet_ticks_before_menu_probe && not screen.dialog then (
      Input.press inp Wire.X release_ms;
      loop 0)
    else (
      (* B advances dialogue and closes tutorial cards without accepting choices. *)
      Input.press inp Wire.B release_ms;
      loop (if screen.dialog then 0 else quiet + 1))
  in
  loop 0
