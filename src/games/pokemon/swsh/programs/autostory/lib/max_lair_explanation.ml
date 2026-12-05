module Input = Switch.Menu_input
module Failure = Engine_run.Failure

type screen = {
  explanation_question : bool;
  advance_arrow : bool;
  yes_selected : bool;
  dialog : bool;
  main_menu : bool;
  adventure_objective : bool;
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
let scientist_correction_heading = 330.
let scientist_correction_ms = 150

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let require inp check code message =
  if Input.wait_for inp ~timeout_ms:prompt_timeout_ms check then Ok ()
  else Error (Failure.cause code message)

let talk_to_scientist inp =
  Input.press inp Wire.A release_ms;
  require inp
    (fun s -> s.explanation_question && (s.advance_arrow || s.yes_selected))
    "explanation_question_missing"
    "The Scientist did not ask whether to explain Dynamax Adventures"

let turn_toward_scientist steps =
  match
    Switch.Stick_tilt.tilt ~degrees:scientist_correction_heading
      ~duration_ms:scientist_correction_ms ~release_ms ()
  with
  | Ok command ->
      steps.submit [ command ];
      Ok ()
  | Error reason -> Error (Failure.cause "scientist_turn_failed" reason)

let open_explanation steps inp =
  match talk_to_scientist inp with
  | Error _ when not (steps.read_screen ()).dialog ->
      let* () = turn_toward_scientist steps in
      talk_to_scientist inp
  | result -> result

let accept_explanation steps =
  let inp = input steps in
  let* () = open_explanation steps inp in
  if not (steps.read_screen ()).yes_selected then
    Input.press inp Wire.A release_ms;
  let* () =
    require inp
      (fun s -> s.explanation_question && s.yes_selected)
      "explanation_yes_missing" "Yes was not selected on the explanation prompt"
  in
  Input.press inp Wire.A release_ms;
  Ok ()

let check_objective steps screen =
  if screen.adventure_objective then steps.close_menu ()
  else
    Error
      (Failure.cause "adventure_objective_missing"
         "The X menu did not show the Try a Dynamax Adventure objective")

let advance_scene steps =
  let inp = input steps in
  let deadline = steps.now () +. float_of_int scene_timeout_ms in
  let rec loop quiet =
    let screen = steps.read_screen () in
    if screen.main_menu then check_objective steps screen
    else if steps.now () >= deadline then
      Error
        (Failure.cause "explanation_timeout" "The Max Lair scene did not end")
    else if quiet >= quiet_ticks_before_menu_probe && not screen.dialog then (
      Input.press inp Wire.X release_ms;
      loop 0)
    else (
      (* B advances the dialogue and closes the tutorial cards. *)
      Input.press inp Wire.B release_ms;
      loop (if screen.dialog then 0 else quiet + 1))
  in
  loop 0

let run steps =
  let* () = accept_explanation steps in
  advance_scene steps
