module Failure = Engine_run.Failure
module Dialog = Sv_readers.Dialog_box

type screen = {
  main_menu : int option;
  options : bool;
  on_row : bool;
  value_set : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Dialog.t;
}

let nothing =
  {
    main_menu = None;
    options = false;
    on_row = false;
    value_set = false;
    yes_no = Not_shown;
    dialog = No_dialog;
  }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  with_target :
    row:string ->
    value:string option ->
    (unit -> (unit, Failure.cause) result) ->
    (unit, Failure.cause) result;
  now : unit -> float;
  log : string -> unit;
}

type setting = Set of { row : string; value : string } | Pass of string

let set row value = Set { row; value }

let settings =
  [
    set "text-speed" "fast";
    set "skip-move-learning" "on";
    set "send-to-boxes" "automatic";
    set "give-nicknames" "off";
    set "vertical-camera-controls" "regular";
    set "horizontal-camera-controls" "regular";
    set "camera-support" "off";
    set "camera-interpolation" "normal";
    set "camera-distance" "close";
    set "autosave" "off";
    set "show-nicknames" "dont-show";
    set "skip-cutscenes" "on";
    Pass "background-music";
    Pass "sound-effects";
    Pass "pokemon-cries";
    set "controller-rumble" "on";
    set "helping-functions" "off";
  ]

let ( let* ) = Result.bind

let failed message =
  Failure.cause "settings_failed"
    ("SV settings: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV settings: " ^ line)

module Input = Sv_actions.Story_input

(* The fork's taps on an Options row: 104 ms down. *)
let tap_timing : Input.press_timing = { hold = 104; release = 400 }
let poll_ms = Input.poll_ms
let wait steps = Input.wait steps.submit
let press steps = Input.press steps.submit
let tap steps = Input.press_with tap_timing steps.submit
let mash steps = Input.mash steps.submit

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

(* The tutorial's save never reads the overworld: the bedroom has no minimap. *)
let save_screen s : Sv_actions.Tutorial_save.screen =
  {
    menu_open = Option.is_some s.main_menu;
    overworld = false;
    yes_no = s.yes_no;
    dialog = s.dialog;
  }

let save_steps steps : Sv_actions.Tutorial_save.game_steps =
  {
    read_screen = (fun () -> save_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

(* Options from the overworld: X, the cursor to Options, A. *)
let options_wait_ms = 10_000

let rec cursor_to_options steps tries =
  let cursor_tries = 4 in
  match (steps.read_screen ()).main_menu with
  | Some row when row = Sv_readers.Main_menu.options_row ->
      press steps Wire.A;
      if
        Option.is_some
          (wait_for steps ~timeout_ms:options_wait_ms (fun s -> s.options))
      then Ok ()
      else Error (failed "the Options list did not open after Options' A.")
  | Some _ when tries < cursor_tries ->
      press steps Wire.Up;
      cursor_to_options steps (tries + 1)
  | _ -> Error (failed "the main menu's cursor was not read on Options.")

let open_options steps =
  log steps "opening Options.";
  let* () = Sv_actions.Tutorial_save.open_menu (save_steps steps) in
  cursor_to_options steps 0

(* A row: Right until the value, then Down. *)
let read_ms = 1500
let value_presses = 3

let value_read steps =
  Option.is_some (wait_for steps ~timeout_ms:read_ms (fun s -> s.value_set))

let value_not_read ~row ~value =
  Error
    (failed
       (Printf.sprintf "%s was not read set to %s after 3 presses of Right." row
          value))

let rec to_value steps ~row ~value pressed =
  if value_read steps then (
    log steps (Printf.sprintf "%s: %s." row value);
    Ok ())
  else if pressed >= value_presses then value_not_read ~row ~value
  else (
    tap steps Wire.Right;
    to_value steps ~row ~value (pressed + 1))

let set_row steps ~row ~value () =
  if Option.is_none (wait_for steps ~timeout_ms:read_ms (fun s -> s.on_row))
  then
    Error (failed (Printf.sprintf "the Options cursor was not read on %s." row))
  else to_value steps ~row ~value 0

let apply steps setting =
  let* () =
    match setting with
    | Set { row; value } ->
        steps.with_target ~row ~value:(Some value) (set_row steps ~row ~value)
    | Pass _ -> Ok ()
  in
  tap steps Wire.Down;
  Ok ()

let rec apply_all steps = function
  | [] -> Ok ()
  | s :: rest ->
      let* () = apply steps s in
      apply_all steps rest

(* The fork's mash of A, then its dialog clearing with a prompt: A advances each
   message and answers each Yes/No with Yes (save these settings; on a new
   save, after a warning, skip cutscenes) until "Your settings have been
   saved." closes onto the main menu. *)
let confirm_limit_ms = 15_000

let rec confirming steps ~deadline ~answered =
  if steps.now () >= deadline then
    Error
      (failed "the settings' prompts did not end on the main menu within 15 s.")
  else
    let s = steps.read_screen () in
    match (s.yes_no, s.dialog) with
    | On_yes, _ ->
        log steps "prompt: Yes.";
        press steps Wire.A;
        confirming steps ~deadline ~answered:true
    | On_no, _ ->
        press steps Wire.Up;
        confirming steps ~deadline ~answered
    | Not_shown, Finished ->
        press steps Wire.A;
        confirming steps ~deadline ~answered
    | Not_shown, No_dialog when answered && Option.is_some s.main_menu -> Ok ()
    | _ ->
        wait steps poll_ms;
        confirming steps ~deadline ~answered

let leave_mash_ms = 2000

let confirm steps =
  press steps Wire.A;
  let deadline = steps.now () +. float_of_int confirm_limit_ms in
  let* () = confirming steps ~deadline ~answered:false in
  mash steps Wire.B leave_mash_ms;
  let s = steps.read_screen () in
  if s.options || Option.is_some s.main_menu then
    Error (failed "a menu stayed open after backing out with B.")
  else Ok ()

let run steps =
  let* () = Sv_actions.Tutorial_save.run (save_steps steps) in
  let* () = open_options steps in
  let* () = apply_all steps settings in
  confirm steps
