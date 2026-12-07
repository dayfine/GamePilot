module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type screen = {
  main_menu : bool;
  save_screen : Swsh_readers.Save_screen.t;
  y_comm_icon : bool;
}

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind

type menu_timing = {
  press_release_ms : int;
  open_timeout_ms : int;
  close_timeout_ms : int;
  save_prompt_timeout_ms : int;
  save_done_timeout_ms : int;
}

let menu_timing =
  {
    press_release_ms = 500;
    open_timeout_ms = 5_000;
    close_timeout_ms = 5_000;
    save_prompt_timeout_ms = 5_000;
    save_done_timeout_ms = 12_000;
  }

type enter_timing = {
  boot_wait_ms : int;
  menu_check_after_ms : int;
  a_interval_ms : int;
  menu_probe_timeout_ms : int;
  save_timeout_ms : int;
}

let enter_timing =
  {
    boot_wait_ms = 8_000;
    menu_check_after_ms = 14_000;
    a_interval_ms = 2_000;
    menu_probe_timeout_ms = 1_500;
    save_timeout_ms = 45_000;
  }

let input steps : screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

let press_open inp =
  Input.press inp Wire.X menu_timing.press_release_ms;
  if
    Input.wait_for inp ~timeout_ms:menu_timing.open_timeout_ms (fun s ->
        s.main_menu)
  then Ok ()
  else Error (Failure.cause "menu_not_open" "X did not open the SwSh main menu")

let open_menu steps =
  if (steps.read_screen ()).main_menu then Ok () else press_open (input steps)

let press_close inp =
  Input.press inp Wire.B menu_timing.press_release_ms;
  if
    Input.wait_for inp ~timeout_ms:menu_timing.close_timeout_ms (fun s ->
        not s.main_menu)
  then Ok ()
  else Error (Failure.cause "menu_not_closed" "B did not close the SwSh menu")

let close_menu steps =
  if not (steps.read_screen ()).main_menu then Ok ()
  else press_close (input steps)

let confirm_control steps =
  if (steps.read_screen ()).y_comm_icon then Ok ()
  else
    let* () = open_menu steps in
    close_menu steps

let wait_save_prompt steps =
  let inp = input steps in
  Input.press inp Wire.R menu_timing.press_release_ms;
  if
    Input.wait_for inp ~timeout_ms:menu_timing.save_prompt_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Prompt)
  then Ok ()
  else Error (Failure.cause "save_no_prompt" "R did not open the Save screen")

let wait_save_finish steps =
  let inp = input steps in
  Input.press inp Wire.A menu_timing.press_release_ms;
  let started =
    Input.wait_for inp ~timeout_ms:menu_timing.save_done_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Saving_or_done)
  in
  if not started then
    Error (Failure.cause "save_not_started" "A did not start saving")
  else if
    Input.wait_for inp ~timeout_ms:menu_timing.save_done_timeout_ms (fun s ->
        s.save_screen = Swsh_readers.Save_screen.Not_shown)
  then (
    steps.log "SwSh save: completed and returned to overworld.";
    Ok ())
  else Error (Failure.cause "save_not_finished" "Save screen did not close")

let save_game steps =
  let* () = open_menu steps in
  let* () = wait_save_prompt steps in
  wait_save_finish steps

let probe_main_menu inp =
  if (inp.Input.read_screen ()).main_menu then true
  else (
    Input.press inp Wire.X menu_timing.press_release_ms;
    Input.wait_for inp ~timeout_ms:enter_timing.menu_probe_timeout_ms (fun s ->
        s.main_menu))

let enter_save steps =
  let inp = input steps in
  let started = steps.now () in
  let menu_check_at =
    started +. float_of_int enter_timing.menu_check_after_ms
  in
  let deadline = started +. float_of_int enter_timing.save_timeout_ms in
  Input.wait inp enter_timing.boot_wait_ms;
  let rec loop () =
    if steps.now () >= deadline then
      Error
        (Failure.cause "enter_save_timeout"
           "SwSh title screen did not reach overworld")
    else if steps.now () >= menu_check_at && probe_main_menu inp then (
      steps.log "SwSh enter_save: overworld reached, closing X menu.";
      close_menu steps)
    else (
      Input.press inp Wire.A enter_timing.a_interval_ms;
      loop ())
  in
  loop ()

type bag_timing = {
  nav_ms : int;
  open_ms : int;
  confirm_ms : int;
  heal_ms : int;
  max_back_presses : int;
}

let bag_timing =
  {
    nav_ms = 400;
    open_ms = 1_400;
    confirm_ms = 700;
    heal_ms = 1_800;
    max_back_presses = 6;
  }

let rec back_to_menu steps inp left =
  if (steps.read_screen ()).main_menu then Ok ()
  else if left <= 0 then
    Error (Failure.cause "bag_not_closed" "B did not return from Bag to X menu")
  else (
    Input.press inp Wire.B bag_timing.confirm_ms;
    ignore
      (Input.wait_for inp ~timeout_ms:bag_timing.confirm_ms (fun s ->
           s.main_menu));
    back_to_menu steps inp (left - 1))

let use_potion steps =
  let inp = input steps in
  let* () = open_menu steps in
  Input.press inp Wire.Right bag_timing.nav_ms;
  Input.press inp Wire.Right bag_timing.nav_ms;
  Input.press inp Wire.A bag_timing.open_ms;
  Input.press inp Wire.A bag_timing.confirm_ms;
  Input.press inp Wire.A bag_timing.confirm_ms;
  Input.press inp Wire.A bag_timing.heal_ms;
  Input.press inp Wire.A bag_timing.confirm_ms;
  let* () = back_to_menu steps inp bag_timing.max_back_presses in
  Input.press inp Wire.Left bag_timing.nav_ms;
  Input.press inp Wire.Left bag_timing.nav_ms;
  steps.log "SwSh potion: healed lead Pokémon and returned to overworld.";
  close_menu steps
