module Failure = Engine_run.Failure
module Input = Story_input

type screen = {
  menu_open : bool;
  overworld : bool;
  yes_no : Sv_readers.Yes_no.t;
  dialog : Sv_readers.Dialog_box.t;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Input.submit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

let failed message =
  Failure.cause "save_failed"
    ("SV save: " ^ message
   ^ " Reload the save made at the checkpoint's start and run it again.")

let log steps line = steps.log ("SV save: " ^ line)
let press steps = Input.press steps.submit
let wait steps = Input.wait steps.submit
let menu_wait_ms = 4000
let menu_presses = 10

(* The menu's 4 s wait, as Input.wait_for's, keeping the screen read last. *)
let wait_menu steps =
  let deadline = steps.now () +. float_of_int menu_wait_ms in
  let rec go () =
    let s = steps.read_screen () in
    if s.menu_open || steps.now () >= deadline then s
    else (
      wait steps Input.poll_ms;
      go ())
  in
  go ()

(* X opens the menu only from the overworld. A talk left up, its advance arrow
   shown, takes B, as the fork's save_game_from_overworld (the save its
   checkpoint_save makes) answers its AdvanceDialogWatcher. *)
let menu_button steps (last : screen) =
  match last.dialog with
  | Finished ->
      log steps "a dialog is up: B.";
      Wire.B
  | No_dialog | Printing -> Wire.X

let rec open_menu_after steps ~last pressed =
  if pressed >= menu_presses then
    Error
      (failed
         "the main menu did not open after 10 presses of X (B on a dialog).")
  else press_for_menu steps ~last pressed

and press_for_menu steps ~last pressed =
  press steps (menu_button steps last);
  let s = wait_menu steps in
  if s.menu_open then Ok () else open_menu_after steps ~last:s (pressed + 1)

let unread =
  {
    menu_open = false;
    overworld = false;
    yes_no = Not_shown;
    dialog = No_dialog;
  }

let open_menu steps = open_menu_after steps ~last:unread 0

let first_menu steps =
  let s = wait_menu steps in
  if s.menu_open then Ok () else open_menu_after steps ~last:s 0

let save_limit_ms = 60_000

(* The save from the menu: R on the menu, A at the Yes/No, B once saved. *)
let rec saving steps ~deadline ~answered ~saved =
  if steps.now () >= deadline then
    Error (failed "the save did not finish within 60 s.")
  else
    let s = steps.read_screen () in
    let again ~answered ~saved = saving steps ~deadline ~answered ~saved in
    match (s.yes_no, s.dialog, s.menu_open) with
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
    | Not_shown, No_dialog, true when saved -> Ok ()
    | Not_shown, No_dialog, true when not answered ->
        log steps "main menu: R to save.";
        press steps Wire.R;
        again ~answered ~saved
    | _ ->
        wait steps Input.poll_ms;
        again ~answered ~saved

let save_in_menu steps =
  log steps "saving from the main menu.";
  wait steps menu_wait_ms;
  let* () = first_menu steps in
  let deadline = steps.now () +. float_of_int save_limit_ms in
  saving steps ~deadline ~answered:false ~saved:false

let save_mash_ms = 1600

let run steps =
  let* () = save_in_menu steps in
  Input.mash steps.submit Wire.B save_mash_ms;
  Ok ()

let leave_presses = 10
let menu_gone_ms = 2000

(* Back out of the menu after the save, as the fork's save_game_from_overworld:
   one B for each read of the main menu (or of a message left up), none once
   the overworld shows. The tutorial's mash went on after the menu had closed,
   and on foot a B in the overworld toggles the crouch: an odd count left the
   player crouched for the next walk. *)
let rec leaving steps ~pressed ~gone_since =
  let s = steps.read_screen () in
  if s.overworld then Ok ()
  else if s.menu_open || s.dialog = Finished then press_to_leave steps pressed
  else menu_gone steps ~pressed ~gone_since

and press_to_leave steps pressed =
  if pressed >= leave_presses then
    Error (failed "the main menu stayed open after 10 presses of B.")
  else (
    log steps "main menu: B.";
    press steps Wire.B;
    leaving steps ~pressed:(pressed + 1) ~gone_since:None)

(* Neither the menu nor the overworld's ball: the menu closing, or a place
   with no minimap yet (the bedroom the game starts in), where the menu gone
   for 2 s is the end. *)
and menu_gone steps ~pressed ~gone_since =
  let now = steps.now () in
  let since = Option.value gone_since ~default:now in
  if now -. since >= float_of_int menu_gone_ms then (
    log steps "the menu is closed, with no minimap.";
    Ok ())
  else (
    wait steps Input.poll_ms;
    leaving steps ~pressed ~gone_since:(Some since))

let run_to_overworld steps =
  let* () = save_in_menu steps in
  leaving steps ~pressed:0 ~gone_since:None
