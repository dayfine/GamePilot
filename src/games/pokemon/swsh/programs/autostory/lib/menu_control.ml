module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = { main_menu : bool; save_screen : Swsh_readers.Save_screen.t }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let press_release_ms = 500
let open_timeout_ms = 5_000
let close_timeout_ms = 5_000
let save_prompt_timeout_ms = 5_000
let save_done_timeout_ms = 12_000

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let press_open inp =
  Input.press inp Wire.X press_release_ms;
  if Input.wait_for inp ~timeout_ms:open_timeout_ms (fun s -> s.main_menu) then
    Ok ()
  else Error (Failure.cause "menu_not_open" "X did not open the SwSh main menu")

let open_menu steps =
  if (steps.read_screen ()).main_menu then Ok () else press_open (input steps)

let press_close inp =
  Input.press inp Wire.B press_release_ms;
  if Input.wait_for inp ~timeout_ms:close_timeout_ms (fun s -> not s.main_menu)
  then Ok ()
  else Error (Failure.cause "menu_not_closed" "B did not close the SwSh menu")

let close_menu steps =
  if not (steps.read_screen ()).main_menu then Ok ()
  else press_close (input steps)

let confirm_control steps =
  let* () = open_menu steps in
  close_menu steps

let wait_save_prompt steps =
  let inp = input steps in
  Input.press inp Wire.R press_release_ms;
  if
    Input.wait_for inp ~timeout_ms:save_prompt_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Prompt)
  then Ok ()
  else Error (Failure.cause "save_no_prompt" "R did not open the Save screen")

let wait_save_finish steps =
  let inp = input steps in
  Input.press inp Wire.A press_release_ms;
  let started =
    Input.wait_for inp ~timeout_ms:save_done_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Saving_or_done)
  in
  if not started then
    Error (Failure.cause "save_not_started" "A did not start saving")
  else if
    Input.wait_for inp ~timeout_ms:save_done_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Not_shown)
  then (
    steps.log "SwSh save: completed and returned to overworld.";
    Ok ())
  else Error (Failure.cause "save_not_finished" "Save screen did not close")

let save_game steps =
  let* () = open_menu steps in
  let* () = wait_save_prompt steps in
  wait_save_finish steps
