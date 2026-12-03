module Failure = Engine_run.Failure
module Input = Switch.Menu_input
module Look_picker = Pokemon_new_game.Look_picker
module Name_keyboard = Pokemon_new_game.Name_keyboard
module Choices = Swsh_actions.New_game_choices

type screen = {
  home : bool;
  language_slot : int option;
  look_slot : int option;
  keyboard_cursor : Switch.Code_keyboard.key option;
  text_pixels : int;
  confirm_yes : bool;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  launch : unit -> (unit, string) result;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let choice_release_ms = 500
let launch_timeout_ms = 60_000
let confirm_timeout_ms = 10_000
let submit_wait_ms = 5_000
let max_lang_steps = 20
let max_submit_presses = 3
let max_confirm_presses = 3
let failed msg = Failure.cause "new_game_failed" ("SwSh new game: " ^ msg)
let log steps msg = steps.log ("SwSh new game: " ^ msg)

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let check_choices choices =
  match Choices.problem choices with
  | Some msg ->
      Error (Failure.cause ~repeats:true "bad_args" ("SwSh new game: " ^ msg))
  | None -> (
      match Choices.language_index choices.language with
      | Some idx -> Ok idx
      | None -> Error (failed ("unsupported language tag: " ^ choices.language))
      )

let launch_error = function
  | Switch.Launch_from_home.Not_on_home ->
      Failure.cause ~repeats:true "new_game_refused"
        "00.00-new-game must start on Switch HOME with no save."
  | Launch_failed e -> failed ("launch from HOME failed: " ^ e)

let launch steps =
  Switch.Launch_from_home.run (input steps) ~log:(log steps)
    ~on_home:(fun s -> s.home)
    ~launch:steps.launch
  |> Result.map_error launch_error

let wait_for_language steps =
  if
    Input.wait_for (input steps) ~timeout_ms:launch_timeout_ms (fun s ->
        Option.is_some s.language_slot)
  then (
    log steps "language grid shown.";
    Ok ())
  else Error (failed "language grid did not show within 60 s of launch.")

let step_toward_language cur target =
  let rows = Swsh_readers.New_game_screen.language_rows in
  let cc = cur / rows and cr = cur mod rows in
  let tc = target / rows and tr = target mod rows in
  if cc < tc then Wire.Right
  else if cc > tc then Wire.Left
  else if cr < tr then Wire.Down
  else Wire.Up

let rec pick_language steps target attempt =
  if attempt >= max_lang_steps then
    Error (failed "language cursor did not reach target.")
  else step_language steps target attempt

and step_language steps target attempt =
  match (steps.read_screen ()).language_slot with
  | None ->
      Input.wait (input steps) Input.poll_ms;
      pick_language steps target (attempt + 1)
  | Some cur when cur = target ->
      log steps (Printf.sprintf "language slot %d: A." cur);
      Input.press (input steps) Wire.A choice_release_ms;
      Ok ()
  | Some cur ->
      Input.press (input steps)
        (step_toward_language cur target)
        choice_release_ms;
      pick_language steps target (attempt + 1)

let look_picker : screen Look_picker.picker =
  {
    shown = (fun s -> Option.is_some s.look_slot);
    highlighted = (fun s -> s.look_slot);
    columns = Swsh_readers.New_game_screen.look_columns;
  }

let pick_look steps look =
  Result.map_error
    (fun e -> failed (Look_picker.message e))
    (Look_picker.pick (input steps) ~log:(log steps) look_picker look)

let keyboard : screen Name_keyboard.reads =
  {
    shown = (fun s -> Option.is_some s.keyboard_cursor);
    cursor = (fun s -> s.keyboard_cursor);
    text_pixels = (fun s -> s.text_pixels);
  }

let type_name steps name =
  let* () =
    Result.map_error failed
      (Name_keyboard.wait_until_shown (input steps) keyboard)
  in
  log steps (Printf.sprintf "typing \"%s\"." name);
  Result.map_error failed
    (Switch.Keyboard_typing.type_text
       (Name_keyboard.typing_steps (input steps) ~log:steps.log keyboard)
       name)

let press_submit_once steps pressed =
  log steps (Printf.sprintf "keyboard: + (%d/%d)." pressed max_submit_presses);
  Input.press (input steps) Wire.Plus choice_release_ms;
  Input.wait_for (input steps) ~timeout_ms:submit_wait_ms (fun s ->
      s.confirm_yes)

let rec submit_name steps pressed =
  if pressed > max_submit_presses then
    Error (failed "confirm screen did not appear after pressing +.")
  else if press_submit_once steps pressed then Ok ()
  else submit_name steps (pressed + 1)

let rec confirm_start steps attempt =
  if attempt >= max_confirm_presses then
    Error (failed "confirm screen stayed after pressing A on Yes.")
  else if (steps.read_screen ()).confirm_yes then (
    log steps "confirm Yes: A.";
    Input.press (input steps) Wire.A choice_release_ms;
    if
      Input.wait_for (input steps) ~timeout_ms:confirm_timeout_ms (fun s ->
          not s.confirm_yes)
    then (
      log steps "opening cutscene started.";
      Ok ())
    else confirm_start steps (attempt + 1))
  else (
    Input.wait (input steps) Input.poll_ms;
    confirm_start steps (attempt + 1))

let run steps (choices : Choices.t) =
  let* lang_idx = check_choices choices in
  log steps (Choices.describe choices);
  let* () = launch steps in
  let* () = wait_for_language steps in
  let* () = pick_language steps lang_idx 0 in
  let* () = pick_look steps choices.look in
  let* () = type_name steps choices.name in
  let* () = submit_name steps 1 in
  confirm_start steps 0
