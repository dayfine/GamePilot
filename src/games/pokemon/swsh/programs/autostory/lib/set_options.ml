module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = {
  main_menu : bool;
  options_shown : bool;
  selected_row : int option;
  selected_column : Swsh_readers.Options_menu.column option;
  save_screen : Swsh_readers.Save_screen.t;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let tap_release_ms = 350
let open_release_ms = 600
let timeout_ms = 5_000
let open_options_timeout_ms = 1_500
let exit_options_timeout_ms = 1_200
let max_menu_tiles = 10
let skip_movies_row = 11

(* Row indices (0-based from top of Options) and target columns:
   0 Text Speed -> Right (Fast), 1 Battle Effects -> Right (Off),
   2 Battle Style -> Right (Set), 3 Send to Boxes -> Right (Automatic),
   4 Give Nicknames -> Right (Don't give), 8 Autosave -> Right (Off),
   11 Skip Movies -> Left (On). *)
let targets =
  let open Swsh_readers.Options_menu in
  [
    (0, Right);
    (1, Right);
    (2, Right);
    (3, Right);
    (4, Right);
    (8, Right);
    (skip_movies_row, Left);
  ]

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

(* The Options menu never needs the Y-Comm icon: it is read as not shown. *)
let menu_screen (s : screen) : Menu_control.screen =
  { main_menu = s.main_menu; save_screen = s.save_screen; y_comm_icon = false }

let menu_steps steps : Menu_control.game_steps =
  {
    read_screen = (fun () -> menu_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    log = steps.log;
  }

let try_open_options steps =
  let inp = input steps in
  Input.press inp Wire.A open_release_ms;
  if
    Input.wait_for inp ~timeout_ms:open_options_timeout_ms (fun s ->
        s.options_shown)
  then true
  else (
    if not (steps.read_screen ()).main_menu then (
      Input.press inp Wire.B open_release_ms;
      ignore (Input.wait_for inp ~timeout_ms (fun s -> s.main_menu)));
    false)

let rec find_options steps tries =
  if tries <= 0 then
    Error
      (Failure.cause "options_not_found" "could not open Options from X menu")
  else if try_open_options steps then Ok ()
  else (
    Input.press (input steps) Wire.Right tap_release_ms;
    find_options steps (tries - 1))

let dir_for_col = function
  | Swsh_readers.Options_menu.Left -> Wire.Left
  | Mid | Right -> Wire.Right

let rec set_column steps row target tries =
  let s = steps.read_screen () in
  if s.selected_column = Some target then Ok ()
  else if tries <= 0 then
    Error
      (Failure.cause "options_value_not_set"
         (Printf.sprintf "Options row %d did not reach target value" row))
  else (
    Input.press (input steps) (dir_for_col target) tap_release_ms;
    set_column steps row target (tries - 1))

let step_down steps n =
  for _ = 1 to n do
    Input.press (input steps) Wire.Down tap_release_ms
  done

let apply_targets steps =
  let rec loop current = function
    | [] -> Ok ()
    | (row, col) :: rest ->
        step_down steps (row - current);
        steps.log (Printf.sprintf "SwSh options: setting row %d" row);
        let* () = set_column steps row col 3 in
        loop row rest
  in
  loop 0 targets

let press_confirm_exit inp =
  Input.press inp Wire.A open_release_ms;
  Input.wait_for inp ~timeout_ms:exit_options_timeout_ms (fun s -> s.main_menu)

let rec confirm_exit steps inp tries =
  if (steps.read_screen ()).main_menu then Ok ()
  else if tries <= 0 then
    Error (Failure.cause "options_not_closed" "could not exit Options menu")
  else if press_confirm_exit inp then Ok ()
  else confirm_exit steps inp (tries - 1)

let exit_options steps =
  let inp = input steps in
  Input.press inp Wire.B open_release_ms;
  confirm_exit steps inp 6

let run steps =
  let msteps = menu_steps steps in
  let* () =
    if (steps.read_screen ()).options_shown then exit_options steps else Ok ()
  in
  let* () = Menu_control.open_menu msteps in
  let* () = find_options steps max_menu_tiles in
  let* () = apply_targets steps in
  let* () = exit_options steps in
  Menu_control.close_menu msteps
