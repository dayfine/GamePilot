module Failure = Engine_run.Failure
module Input = Story_input

type screen = {
  main_menu : int option;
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

let wait_for steps ~timeout_ms check =
  Input.wait_for ~submit:steps.submit ~now:steps.now ~read:steps.read_screen
    ~timeout_ms check

let menu_wait_ms = 4000
let menu_presses = 10
let on_menu s = Option.is_some s.main_menu

let rec open_menu_after steps pressed =
  if pressed >= menu_presses then
    Error (failed "the main menu did not open after 10 presses of X.")
  else (
    press steps Wire.X;
    match wait_for steps ~timeout_ms:menu_wait_ms on_menu with
    | Some _ -> Ok ()
    | None -> open_menu_after steps (pressed + 1))

let open_menu steps = open_menu_after steps 0

let first_menu steps =
  match wait_for steps ~timeout_ms:menu_wait_ms on_menu with
  | Some _ -> Ok ()
  | None -> open_menu steps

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
        wait steps Input.poll_ms;
        again ~answered ~saved

let save_mash_ms = 1600

let run steps =
  log steps "saving from the main menu.";
  wait steps menu_wait_ms;
  let* () = first_menu steps in
  let deadline = steps.now () +. float_of_int save_limit_ms in
  let* () = saving steps ~deadline ~answered:false ~saved:false in
  Input.mash steps.submit Wire.B save_mash_ms;
  Ok ()
