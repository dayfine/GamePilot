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

(* Press timings in ms: the fork's button presses (160 ms down, 840 ms up),
   its taps on an Options row (104 ms down), and a mash's presses. *)
type press_timing = { hold : int; release : int }

let button = { hold = 160; release = 840 }
let tap_timing = { hold = 104; release = 400 }
let mash_timing = { hold = 80; release = 120 }
let poll_ms = 250
let wait steps ms = steps.submit [ Wire.Wait { wait_ms = ms } ]

let press_with t steps b =
  steps.submit [ Wire.press ~hold_ms:t.hold ~cooldown_ms:t.release [ b ] ]

let press = press_with button
let tap = press_with tap_timing

(* The button mashed for [ms]. *)
let mash steps b ms =
  let n = ms / (mash_timing.hold + mash_timing.release) in
  steps.submit
    (List.init n (fun _ ->
         Wire.press ~hold_ms:mash_timing.hold ~cooldown_ms:mash_timing.release
           [ b ]))

let wait_for steps ~timeout_ms check =
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec go () =
    let s = steps.read_screen () in
    if check s then Some s
    else if steps.now () >= deadline then None
    else (
      wait steps poll_ms;
      go ())
  in
  go ()

(* The tutorial save: X every 4 s, at most 10, until the main menu. *)
let menu_wait_ms = 4000
let menu_presses = 10
let on_menu s = Option.is_some s.main_menu

let rec open_menu steps pressed =
  if pressed >= menu_presses then
    Error (failed "the main menu did not open after 10 presses of X.")
  else (
    press steps Wire.X;
    match wait_for steps ~timeout_ms:menu_wait_ms on_menu with
    | Some _ -> Ok ()
    | None -> open_menu steps (pressed + 1))

let first_menu steps =
  match wait_for steps ~timeout_ms:menu_wait_ms on_menu with
  | Some _ -> Ok ()
  | None -> open_menu steps 0

let save_limit_ms = 60_000

(* The save from the menu: R on the menu, A at the Yes/No, B once saved. *)
let rec saving steps ~deadline ~answered ~saved =
  if steps.now () >= deadline then
    Error (failed "the save did not finish within 60 s.")
  else
    let s = steps.read_screen () in
    let again ~answered ~saved = saving steps ~deadline ~answered ~saved in
    match (s.yes_no, s.dialog, s.main_menu) with
    | (On_yes | On_no), _, _ ->
        log steps "save prompt: A.";
        press steps Wire.A;
        again ~answered:true ~saved
    | Not_shown, Finished, _ when answered ->
        log steps "saved: B.";
        press steps Wire.B;
        again ~answered ~saved:true
    | Not_shown, Finished, _ ->
        press steps Wire.A;
        again ~answered ~saved
    | Not_shown, No_dialog, Some _ when saved -> Ok ()
    | Not_shown, No_dialog, Some _ when not answered ->
        log steps "main menu: R to save.";
        press steps Wire.R;
        again ~answered ~saved
    | _ ->
        wait steps poll_ms;
        again ~answered ~saved

let save_mash_ms = 1600

let save_game steps =
  log steps "saving from the main menu.";
  wait steps menu_wait_ms;
  let* () = first_menu steps in
  let deadline = steps.now () +. float_of_int save_limit_ms in
  let* () = saving steps ~deadline ~answered:false ~saved:false in
  mash steps Wire.B save_mash_ms;
  Ok ()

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
  let* () = open_menu steps 0 in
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
  let* () = save_game steps in
  let* () = open_options steps in
  let* () = apply_all steps settings in
  confirm steps
