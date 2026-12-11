module Failure = Engine_run.Failure
module Choices = New_game_choices
module Input = Switch.Menu_input
module Look_picker = Pokemon_new_game.Look_picker
module Name_keyboard = Pokemon_new_game.Name_keyboard
open New_game_screen

type game_steps = {
  read_screen : unit -> New_game_screen.t;
  submit : Wire.command list -> unit;
  launch : unit -> (unit, string) result;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let with_hint message = message ^ " " ^ Choices.by_hand_hint

let refused message =
  Failure.cause ~repeats:true "new_game_refused" (with_hint message)

let failed message =
  Failure.cause "new_game_failed" (with_hint ("AutoStory intro: " ^ message))

let input steps : New_game_screen.t Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let wait steps ms = Input.wait (input steps) ms
let press steps button release_ms = Input.press (input steps) button release_ms

let wait_for steps ~timeout_ms check =
  Input.wait_for (input steps) ~timeout_ms check

let intro_log steps line = steps.log ("AutoStory intro: " ^ line)

let not_on_home =
  refused
    "AutoStory: 00.00-new-game starts a new game (no save) from the Switch \
     HOME. It is not on screen; pressed B once to wake the screen, nothing \
     else was pressed."

let launch steps =
  Result.map_error
    (function
      | Switch.Launch_from_home.Not_on_home -> not_on_home
      | Launch_failed e -> failed ("the launch from HOME failed: " ^ e))
    (Switch.Launch_from_home.run (input steps) ~log:(intro_log steps)
       ~on_home:(fun s -> s.home)
       ~launch:steps.launch)

(* The logos before the language list take about 15 s, with no press. *)
let launch_limit_ms = 60_000
let ms_per_s = 1000
let language_list s = Option.is_some s.language_entry

let language_list_missing =
  Printf.sprintf "the language list did not show within %d s of the launch."
    (launch_limit_ms / ms_per_s)

let wait_for_language_list steps =
  if wait_for steps ~timeout_ms:launch_limit_ms language_list then (
    steps.log "AutoStory intro: the language list shows.";
    Ok ())
  else Error (failed language_list_missing)

let list_rows = 5
let list_cell entry = (entry / list_rows, entry mod list_rows)
let language_tries = 20
let language_tap_release_ms = 600
let choice_release_ms = 500

let language_not_reached (info : Choices.language_info) =
  Error
    (failed
       (Printf.sprintf "the language list's highlight did not reach %s."
          info.tag))

let language_picked steps (info : Choices.language_info) =
  steps.log
    (Printf.sprintf "AutoStory intro: language %s (entry %d): A." info.tag
       info.list_entry);
  press steps Wire.A choice_release_ms

(* grid_moves' first step: column first, then row. *)
let first_move entry (info : Choices.language_info) =
  Input.first_move ~from:(list_cell entry) ~to_:(list_cell info.list_entry)

(* One read of the list: [Some outcome] when picking ends, [None] to read
   again. *)
let language_step steps (info : Choices.language_info) = function
  | None ->
      wait steps Input.poll_ms;
      None
  | Some entry when entry = info.list_entry ->
      language_picked steps info;
      Some (Ok ())
  | Some entry -> (
      match first_move entry info with
      | None -> Some (language_not_reached info)
      | Some b ->
          press steps b language_tap_release_ms;
          None)

(* At most 20 reads: on the language's entry A, else one D-pad step toward
   it, column first; taps less than 600 ms apart are dropped. *)
let rec pick_language steps (info : Choices.language_info) attempt =
  if attempt >= language_tries then language_not_reached info
  else
    match language_step steps info (steps.read_screen ()).language_entry with
    | Some outcome -> outcome
    | None -> pick_language steps info (attempt + 1)

let look_columns = 4

let look_picker : New_game_screen.t Look_picker.picker =
  {
    shown = (fun s -> s.look_picker);
    highlighted = (fun s -> s.look);
    columns = look_columns;
  }

let pick_look steps look =
  Result.map_error
    (fun e -> failed (Look_picker.message e))
    (Look_picker.pick (input steps) ~log:(intro_log steps) look_picker look)

let keyboard : New_game_screen.t Name_keyboard.reads =
  {
    shown = (fun s -> s.name_keyboard);
    cursor = (fun s -> s.keyboard_cursor);
    text_pixels = (fun s -> s.text_pixels);
  }

(* In Simplified Chinese and Korean the keyboard's English (letters) key comes
   first ({!Letters_mode}). *)
let typing_steps steps =
  Name_keyboard.typing_steps (input steps) ~log:steps.log keyboard

(* One + submits the name; Chinese keyboards first take one to accept it. *)
let submit_presses = 3
let on_confirm s = s.confirm_choices

(* One +; whether Confirm Choices then read within 5 s. *)
let plus steps pressed =
  let submit_wait_ms = 5000 in
  steps.log
    (Printf.sprintf "AutoStory intro: keyboard: + (%d of at most %d)." pressed
       submit_presses);
  press steps Wire.Start choice_release_ms;
  wait_for steps ~timeout_ms:submit_wait_ms on_confirm

(* + at most 3 times until Confirm Choices reads, stopping when the keyboard
   is gone; then Confirm Choices within 15 s. *)
let rec submit_name steps pressed =
  if pressed > submit_presses then confirm_at_last steps
  else if plus steps pressed then (
    steps.log "AutoStory intro: Confirm Choices shows.";
    Ok ())
  else if not (steps.read_screen ()).name_keyboard then confirm_at_last steps
  else (
    steps.log "AutoStory intro: keyboard: still open after +.";
    submit_name steps (pressed + 1))

and confirm_at_last steps =
  let confirm_wait_ms = 15_000 in
  if wait_for steps ~timeout_ms:confirm_wait_ms on_confirm then Ok ()
  else Error (failed "Confirm Choices did not show after the name's +.")

let type_name steps (c : Choices.t) =
  let* () =
    Result.map_error failed
      (Name_keyboard.wait_until_shown (input steps) keyboard)
  in
  steps.log
    (Printf.sprintf
       "AutoStory intro: keyboard: its 0/N counter is not read; the language's \
        limit (%d) holds."
       (Choices.info c.language).name_limit);
  let* () =
    match c.language with
    | Choices.Chinese_simplified | Choices.Korean ->
        Result.map_error failed (Letters_mode.switch (typing_steps steps))
    | _ -> Ok ()
  in
  steps.log (Printf.sprintf "AutoStory intro: typing \"%s\"." c.name);
  let* () =
    Result.map_error
      (fun e -> failed e)
      (Switch.Keyboard_typing.type_text (typing_steps steps) c.name)
  in
  submit_name steps 1

let run steps (c : Choices.t) =
  match Choices.problem c with
  | Some p -> Error (refused p)
  | None ->
      let* () = launch steps in
      let* () = wait_for_language_list steps in
      let* () = pick_language steps (Choices.info c.language) 0 in
      let* () = pick_look steps c.look in
      type_name steps c
