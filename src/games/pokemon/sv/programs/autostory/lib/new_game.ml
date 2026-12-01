module Failure = Engine_run.Failure
module Choices = Sv_actions.New_game_choices
module Input = Switch.Menu_input
module Look_picker = Pokemon_new_game.Look_picker
module Name_keyboard = Pokemon_new_game.Name_keyboard

type screen = {
  home : bool;
  language_row : int option;
  label_row : int option;
  look_picker : bool;
  look : int option;
  keyboard_cursor : Switch.Code_keyboard.key option;
  text_pixels : int;
  ready_row : int option;
}

let nothing =
  {
    home = false;
    language_row = None;
    label_row = None;
    look_picker = false;
    look = None;
    keyboard_cursor = None;
    text_pixels = 0;
    ready_row = None;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  launch : unit -> (unit, string) result;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let by_hand_hint =
  "To play the choices by hand, stop the run and pick them on the console."

let refused message =
  Failure.cause ~repeats:true "new_game_refused" (message ^ " " ^ by_hand_hint)

let failed message =
  Failure.cause "new_game_failed"
    ("SV new game: " ^ message ^ " " ^ by_hand_hint)

let log steps line = steps.log ("SV new game: " ^ line)

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let wait steps ms = Input.wait (input steps) ms
let press steps button release_ms = Input.press (input steps) button release_ms

let wait_for steps ~timeout_ms check =
  Input.wait_for (input steps) ~timeout_ms check

let choice_release_ms = 500

let not_on_home =
  refused
    "00.00-new-game starts a new game (no save) from the Switch HOME. It is \
     not on screen; pressed B once to wake the screen, nothing else was \
     pressed."

let launch steps =
  Result.map_error
    (function
      | Switch.Launch_from_home.Not_on_home -> not_on_home
      | Launch_failed e -> failed ("the launch from HOME failed: " ^ e))
    (Switch.Launch_from_home.run (input steps) ~log:(log steps)
       ~on_home:(fun s -> s.home)
       ~launch:steps.launch)

let launch_limit_ms = 60_000

let wait_for_language_list steps =
  if
    wait_for steps ~timeout_ms:launch_limit_ms (fun s ->
        Option.is_some s.language_row)
  then (
    log steps "the language list shows.";
    Ok ())
  else
    Error (failed "the language list did not show within 60 s of the launch.")

let language_tries = 24
let language_tap_release_ms = 600
let last_row = Sv_readers.Language_list.rows - 1

let language_not_reached tag =
  Error
    (failed
       (Printf.sprintf "the language list's highlight did not reach %s." tag))

(* [seen]: the row the label last read on, never the highlighted one. *)
let rec pick_language steps tag ~seen attempt =
  let tap b =
    press steps b language_tap_release_ms;
    pick_language steps tag ~seen (attempt + 1)
  in
  if attempt >= language_tries then language_not_reached tag
  else
    let s = steps.read_screen () in
    match (s.language_row, s.label_row, seen) with
    | None, _, _ ->
        wait steps Input.poll_ms;
        pick_language steps tag ~seen (attempt + 1)
    | Some h, Some row, _ when row <> h ->
        let seen = Some row in
        press steps
          (if row > h then Wire.Down else Wire.Up)
          language_tap_release_ms;
        pick_language steps tag ~seen (attempt + 1)
    | Some h, None, Some row when row = h ->
        log steps (Printf.sprintf "language %s (row %d): A." tag h);
        press steps Wire.A choice_release_ms;
        Ok ()
    | Some h, None, Some row -> tap (if row > h then Wire.Down else Wire.Up)
    | Some h, _, _ -> tap (if h = last_row then Wire.Up else Wire.Down)

let look_picker : screen Look_picker.picker =
  {
    shown = (fun s -> s.look_picker);
    highlighted = (fun s -> s.look);
    columns = 4;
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

let on_ready s = Option.is_some s.ready_row
let submit_presses = 3

let rec submit_name steps pressed =
  let submit_wait_ms = 5000 in
  if pressed > submit_presses then
    Error (failed "the ready screen did not show after the name's +.")
  else (
    log steps (Printf.sprintf "keyboard: + (%d of at most 3)." pressed);
    press steps Wire.Plus choice_release_ms;
    next_plus steps pressed (wait_for steps ~timeout_ms:submit_wait_ms on_ready))

and next_plus steps pressed ready =
  if ready then Ok () else submit_name steps (pressed + 1)

let rec confirm_ready steps attempt =
  let ready_tries = 3 and gone_wait_ms = 10_000 in
  match (steps.read_screen ()).ready_row with
  | Some 0 ->
      log steps "Ready!: A.";
      press steps Wire.A choice_release_ms;
      if wait_for steps ~timeout_ms:gone_wait_ms (fun s -> not (on_ready s))
      then (
        log steps "the opening movie starts.";
        Ok ())
      else Error (failed "the ready screen stayed after Ready!'s A.")
  | Some _ when attempt < ready_tries ->
      press steps Wire.Up choice_release_ms;
      confirm_ready steps (attempt + 1)
  | _ -> Error (failed "Ready! was not read highlighted on the ready screen.")

let run steps (c : Choices.t) =
  match Choices.problem c with
  | Some p -> Error (refused p)
  | None ->
      log steps ("choices: " ^ Choices.describe c ^ ".");
      let* () = launch steps in
      let* () = wait_for_language_list steps in
      let* () = pick_language steps c.language ~seen:None 0 in
      let* () = pick_look steps c.look in
      let* () = type_name steps c.name in
      let* () = submit_name steps 1 in
      confirm_ready steps 0
